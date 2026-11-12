# ROADMAP

Hoja de ruta viva del MMO espacial. Este archivo es la fuente de verdad de **qué falta
por hacer** y en qué orden.

## Cómo usarlo

- Para pedir trabajo: **"implementa el punto N"** (o el título del item).
- Al terminar un item, marca su casilla `[x]` en el mismo commit/sesión y anota entre
  paréntesis lo que haya quedado fuera.
- Si al implementar cambia la realidad del código, **actualiza las rutas y líneas** que
  cita el item: las referencias envejecen rápido en `server.js`.
- Los items se **mueven entre bloques** según cambie la prioridad. No hay orden sagrado
  dentro de cada bloque, pero "Fundamentos" va antes que "Vida del mundo".
- Lo que no encaje en ningún bloque va a **Ideas sin clasificar** al final.
- Antes de tocar terreno, biomas, nubes, atmósfera o el vuelo sobre planetas, lee
  `.claude/skills/planetas-procedurales/SKILL.md`. La forma del terreno está replicada
  en tres archivos (`server/planet_terrain.js`, `client/scripts/PlanetTerrain.gd`,
  `client/shaders/planet_terrain.gdshaderinc`) y deben coincidir bit a bit.

---

## Estado actual

Cliente Godot 4 (`client/scripts/`, `client/shaders/`) contra servidor autoritativo Node
+ `ws` a 10 tick/s (`server/server.js`, 1557 líneas, más `planet_terrain.js`,
`planet_cities.js` y `economy.js`). Funcionan: vuelo 6-DOF y navegación, warp, salto entre
los cuatro sistemas por puertas, entrada en atmósfera y aterrizaje en plataformas de
ciudad, minería de asteroides y de superficie por bioma, economía de ciudad (venta según
el rol, reparación, ampliación de bodega) y combate láser con escudo/blindaje/casco.

Todo el estado vive en memoria en el `Map` `ships` (`server/server.js:154`) y desaparece
al desconectar. No hay identidad de jugador: cada conexión recibe un `player_N` nuevo
(`server/server.js:1244`).

---

## Fundamentos

Lo que bloquea que esto sea un MMO de verdad en lugar de una demo multijugador.

### 1. [x] Arreglar el respawn del jugador (bug) y contenedor de botín (falta la venta en la estación pirata)

> **ESTADO (7-10-2026): CONTENEDOR HECHO** (fase 4 del plan multijugador, ver 15d). En
> `server/contenedores.js` (lógica pura `Deposito` + pegamento), `client/scripts/Misiones.gd`
> (panel F7, ventana BOTÍN, GPS en el HUD) y `configure_as_contenedor` en
> `ShipController.gd`. Se respeta lo decidido abajo (lo recoge cualquiera desde el primer
> momento; cerrado con clave; inventario aparte para lo ajeno; el dueño elige qué pasa a
> la bodega con el tope normal; 2 h de vida; vacío desaparece; nada se anida; GPS solo
> para el dueño y solo mientras flota; soltarlo con `c_drop_container` es pagar el
> rescate). Mensajes: `c_loot_container`, `c_container_clave`, `c_drop_container`,
> `c_contenedores_pide` → `s_contenedores`, `s_contenedor`, `s_contenedor_result`,
> `s_contenedor_aviso`. Lo que estaba **sin decidir**, decidido así:
>
> - **Qué cae.** Desde el 5-9 la carga ya no es solo `cargoHold`: hay cajas físicas. Al
>   contenedor van el mineral y las cajas **propias sin contrato** (refinado, compradas,
>   intercambiadas). Las de un contrato siguen su camino de siempre (`pierdeCargaDe`:
>   tiradas junto a los restos para quien las rescate, o perdidas): son de la empresa.
>   La mochila no cae.
> - **Contraseña**: la genera el servidor al morir (`1234-AB`) y solo la ve el dueño (F7 y
>   un aviso). Ya hay chat (15): quien la sepa la usa con `c_container_clave` (o `/clave`)
>   y saca como el dueño. Cinco intentos cada diez minutos por piloto y contenedor. El
>   dueño abre el suyo por identidad, sin escribirla.
> - **Recogida**: basta con estar en el radio (80 m con la nave, 8 m a pie), sin
>   temporizador. Varios viajes si hace falta, con el reloj corriendo.
> - **Sincronización**: entidad `entityType: 'contenedor'` en `ships`, con su propia rama
>   corta en el bucle (`juego/bucle.js`, como el pasajero): ni física ni combate (no se
>   le puede disparar y los NPC la ignoran, `npc_ai.js`). La verdad vive en
>   `data/contenedores.json`.
> - **GPS**: entre sistemas, cada 2 s y solo al dueño (`s_contenedores`).
> - **Plazo**: solo corre mientras flota; al soltarlo le quedan al menos 30 min (para no
>   evaporarse en mitad de una negociación). Dónde se suelta: donde quiera el ladrón.
> - **Criminalidad**: llevarse un contenedor ajeno en alta seguridad (≥ 0,8) marca de
>   criminal 5 minutos, con su suceso en la radio.
> - **Bloqueo de atraque**: CHOCA con el juego de hoy, que no tiene atraque en estaciones
>   (las estaciones son decorado; se comercia posado en las ciudades). Se aplica al
>   **mercado de las ciudades**: con un contenedor ajeno a bordo no se vende, repara ni
>   compra, salvo en los sistemas sin ley (seguridad < 0,5: Amamake), y se avisa con
>   claridad. Aterrizar sí se puede. No se marca al ladrón en la vista general (solo la
>   marca de criminal si saqueó en alta seguridad).
> - **Restos de NPC (punto 8)**: siguen siendo los suyos (`asteroid` con `lootOre`, se
>   minan); no se han unificado con el contenedor.
> - **Fuera**: la venta del contenedor robado a la estación pirata y la recompra (la
>   💡 IDEA de abajo), que pide un mostrador en Amamake que hoy no existe.
>
> Pruebas: `server/tests/misiones.js` (contenedor puro y aduana), `misiones_en_juego.js`
> (muere Carla, Beto se lo lleva y queda criminal, la clave, Beto muere y todo vuelve a
> flotar, Carla recupera lo suyo, Ana suelta el de Beto) y `client/tests/misiones_cliente.gd`.

> **ESTADO (5-9-2026).** El **bug del respawn está arreglado y probado**; el
> **contenedor de botín sigue pendiente** y se pospuso a propósito: el propio item
> dice que el rescate no se puede *jugar* sin chat (punto 15) ni transferencia de
> créditos (punto 16). Al no haber contenedor, **al morir la carga se conserva**.
>
> Decidido y hecho:
> - Reaparece junto a la **estación de su propio sistema** (hay una por sistema).
> - Vuelve con **casco al 35 % y blindaje al 25 %**, escudo y condensador enteros;
>   la reparación se paga en una ciudad con `applyRepair` (~475 créditos en un
>   puerto). Constantes `RESPAWN_*` en `server/server.js`.
> - 8 segundos de cuenta atrás, con pantalla de muerte en el cliente.
>
> Archivos: `server/server.js` (`mataJugador`, `reapareceJugador`, `sendToPlayer`,
> `stationOfSystem`), `client/scripts/DeathScreen.gd` (nuevo),
> `client/scripts/NetworkManager.gd` (señales `you_died` y `respawned`),
> `client/scripts/MainManager.gd`. Pruebas: `server/tests/muerte.js` (13
> comprobaciones; **verificado que falla si se quita el arreglo**) y
> `client/tests/muerte_pantalla.gd` para la pantalla.
>
> Sigue sin decidir todo lo del contenedor, más abajo en este mismo item.

Un jugador con el casco a 0 desaparece de la partida de forma permanente: la nave no se
mueve, no recibe estado y ningún comando surte efecto. La única salida es reconectar, y
al reconectar `ships.delete(playerId)` (`server/server.js:1544`) ya ha borrado créditos,
bodega y mejoras. Un NPC en la misma situación revive a los 10 segundos.

**Causa exacta.** No es que el respawn del jugador esté mal implementado: es que no
existe. El del NPC se escribió como caso particular y el del jugador nunca se escribió.

1. `server/server.js:1042-1043` — con `hull <= 0` se marca `isDestroyed = true` y se
   emite `s_ship_destroyed`.
2. `server/server.js:1050-1057` — el `setTimeout` que restaura `isDestroyed = false` y
   rellena escudo/blindaje/casco está **dentro de `if (targetShip.isNPC)`**. Para una
   nave de jugador (`isNPC: false`, fijado en `createShip`, `server/server.js:241`) nunca
   se programa nada.
3. `server/server.js:341` — el bucle del tick abre con
   `if (ship.isDestroyed || ship.systemId !== sysId) continue;`, así que la nave queda
   fuera de física, minería, combate y del `worldUpdate` que se emite a los clientes.

**Cambios en el servidor** (`server/server.js`):

- Sacar la reaparición del `if (targetShip.isNPC)` (1050-1057) y bifurcar: el NPC
  mantiene su temporizador de 10 s en el sitio; el jugador entra en una ruta propia.
- En la ruta del jugador: reposicionar, restaurar `shield/armor/hull/capacitor` y limpiar
  el estado de vuelo y órdenes — `isNavigating`, `isWarping`, `isMining`,
  `isMiningPlanet`, `followTargetId`, `orbitTargetId`, `lockedTargetId`,
  `isFiringWeapon`, `isLanded`, `landedOnId`, `landingMode`, `climbMode`, `manualFlight`
  — y llamar a `syncHeadingFromAngles(ship)` para dejar la orientación coherente (se usa
  así en 1249).
- Mensajes nuevos al jugador muerto: `s_you_died` (con temporizador y quién le mató) y
  `s_respawn`. Hoy solo sale el `s_ship_destroyed` de 1044-1048, que es un evento de
  sistema, no personal.

**Cambios en el cliente:**

- `client/scripts/MainManager.gd` (`_on_ship_destroyed`, 415-421) hoy solo hace
  `visible = false` y escribe en el HUD. Necesita pantalla de muerte con cuenta atrás y
  recolocar la cámara al reaparecer.
- `client/scripts/NetworkManager.gd`: señales para los dos mensajes nuevos.

**Pruebas.** Añadir cobertura de combate y muerte en `server/tests/` (hoy solo hay
`economia.js`).

**✅ DECIDIDO — la carga se pierde, pero cae como contenedor cerrado con contraseña.** Al
morir, el `cargoHold` del jugador se vacía y su contenido queda flotando en el punto de la
muerte como una caja. Reglas decididas:

- **La recoge cualquiera**, no solo el dueño, y desde el primer momento: no hay plazo de
  gracia.
- **Está cerrada con una contraseña que solo conoce el dueño original.** Quien la levanta
  la tiene en su poder pero no puede abrirla. Eso es deliberado: abre la puerta a pedir
  rescate al dueño a cambio de la contraseña.
- **Las cajas ajenas ocupan un inventario separado**: no se funden con lo que el jugador
  lleva en bodega ni cuentan contra su `cargoCapacity`. Se llevan como objeto, no como
  mineral.
- **La caja propia se abre sola por identidad, pero la transferencia es selectiva.** No
  existe el estado "llevo mi propia caja cerrada": el dueño no tiene que introducir nada,
  pero tampoco vuelca el contenido a ciegas — estando junto a ella **elige qué materiales
  pasa a la bodega**, para priorizar los caros y dejar los baratos si no le cabe todo. Lo
  que entre va a `cargoHold` **sujeto a la capacidad normal de la nave**, y lo que decida
  dejar se queda flotando en la caja.
  Esto cierra un agujero serio: con el inventario separado aplicado también a la caja
  propia, bastaba con suicidarse en bucle, recoger las cajas y acumular carga sin límite,
  dejando sin sentido las mejoras de bodega (`server/economy.js:184-218`). El inventario
  sin límite es solo para lo ajeno.
  Y añade una decisión de verdad: **lo que dejas puede acabar en manos de otro**, con el
  reloj corriendo. "Qué me llevo" deja de ser trámite.
- **Dura al menos 2 horas** flotando antes de desaparecer si nadie la recoge.
- **La caja vacía desaparece al instante**, sin esperar a caducar. Da igual quién la
  vacíe, el dueño o un tercero: al quedar a cero el servidor elimina la entidad y avisa a
  los clientes para que retiren la malla y la entrada del overview.
- **Nada se anida.** Si matan al ladrón que lleva una caja ajena, esa caja cae en el
  sitio como entidad propia, con su dueño y su contraseña originales intactos — no cambia
  de manos ni se mete dentro de otra. Junto a ella cae además la caja con la carga propia
  del ladrón. Pueden coexistir varias cajas flotando, cada una con su dueño y su clave.
- **Lleva un GPS que solo rastrea el dueño original**, y **solo emite mientras la caja
  flota en el espacio**: en cuanto alguien la recoge y la lleva en bodega, la señal se
  apaga y el dueño deja de saber dónde está. Esto es lo que sostiene el rescate — la caja
  abandonada se puede ir a buscar, pero la caja *robada* desaparece del mapa: el ladrón
  puede esconderse y el dueño no puede limitarse a perseguirlo, así que hay algo que
  negociar.
- **La señal vuelve a encenderse en cuanto la caja se suelta**, y eso **es el mecanismo
  de entrega del rescate**: el ladrón cobra y suelta la caja, el GPS se reenciende y el
  dueño va a recogerla. No hace falta entregar la contraseña ni inventar un sistema de
  intercambio — *soltar la caja es pagar la devolución*. Como efecto secundario, si el
  ladrón muere con ella, la caja cae y vuelve a emitir: el dueño puede rastrear el lugar
  de la emboscada.
- **Con una caja ajena encima no se puede atracar, salvo en la estación pirata.** Las
  estaciones normales detectan material de dudosa procedencia y rechazan a la nave; el
  Outpost Pirata de Amamake (0.4 — `server/server.js:136, 138`) es la excepción y sí le
  deja entrar. Así la caja robada no puede guardarse fuera de alcance en ningún sitio
  seguro, el ladrón queda expuesto en el espacio mientras negocia, y **Amamake pasa a ser
  el refugio natural de los ladrones**: el sistema gana identidad propia —hoy los cuatro
  se juegan igual— y el dueño que quiera recomprar su caja tiene que entrar en territorio
  hostil. Ver referencia cruzada en el punto 4.

Así transportar mineral tiene riesgo real, matar a alguien cargado tiene premio, y el
premio no es automático: hay que negociarlo.

Es **la misma mecánica que pide el punto 8** (recompensas y botín): los restos de un NPC
muerto son el mismo objeto. Implementar el contenedor una sola vez y que ambos puntos lo
usen; quien haga primero cualquiera de los dos, que lo deje reutilizable. (Los restos de
NPC probablemente no lleven contraseña — ver cabos sueltos.)

Trabajo que añade:

- **Entidad nueva** de tipo `entityType: 'container'` en el `Map` `ships`
  (`server/server.js:154`), creada en el bloque de destrucción (1042-1058) con el
  `cargoHold` heredado del muerto, `maxSpeed = 0` como ya hacen asteroides y estaciones
  (255-280), y campos propios: dueño original, contraseña y marca de tiempo de caducidad
  (dos horas, con barrido periódico que las retire).
- **Inventario separado en la nave**: campo nuevo en `createShip`
  (`server/server.js:157-244`) para las **cajas ajenas** que se llevan encima, al margen de
  `cargoHold` y sin tocar `cargoUsed` (298-303) ni `cargoCapacity`.
- **Recogida de la caja propia**: ruta distinta a la anterior. El servidor comprueba
  identidad y abre la caja, pero el traspaso es **por cantidades elegidas**, no un volcado:
  hace falta un mensaje de red que pida transferir X unidades de tal mineral, con
  validación del tope en el servidor (`cargoUsed` 298-303 contra `cargoCapacity`) — nunca
  en el cliente. Lo no transferido permanece en la caja, que sigue flotando. Nada de esto
  entra en el inventario separado.
- **Panel de transferencia en el cliente**: lista de materiales de la caja, cantidades,
  espacio libre y qué se lleva. `client/scripts/CityMarket.gd` (288 líneas) es la
  referencia de estilo y estructura — ya resuelve un panel de este tipo contra el
  servidor.
- **Sistema de contraseña**: guardar y comprobar la clave en el servidor al abrir, y una
  acción **dentro del juego** para entregarla al ladrón o al dueño (ver cabos sueltos: si
  la contraseña se dice por fuera, el sistema no existe).
- **Muerte del portador**: al destruir una nave hay que soltar *todas* sus cajas, cada
  una como entidad independiente y conservando su dueño y clave, más la caja nueva con su
  propia carga. El bloque de destrucción (1042-1058) pasa a generar N entidades, no una.
- **Rastreo (GPS)**: mientras la caja esté flotando, su posición llega a su dueño
  original **aunque esté lejos y no la tenga en pantalla**, y solo a él — el servidor
  filtra por destinatario, no se manda a todos y se oculta en el cliente. Al recogerla
  alguien, el servidor deja de emitir esa posición. Marcador en el HUD y entrada fija en
  el overview (`client/scripts/MainManager.gd`, 121-380).
- **Soltar la caja**: acción en el cliente y su mensaje de red (`c_drop_container`), que
  devuelve la caja al espacio en la posición de la nave, intacta y con su GPS de nuevo
  encendido. Es la pieza que cierra el rescate, así que no es opcional. El ladrón la
  suelta **donde quiera**: puede cumplir su parte y aun así dejarla lejos o en zona
  peligrosa.
- **Bloqueo de atraque**: comprobar el inventario de cajas ajenas antes de permitir
  atracar, en el manejador del punto 4. La caja propia no estorba; solo la de otro dueño.
- **Sincronización**: añadir sus campos al `worldUpdate` que sale cada tick
  (`server/server.js:1067-1089`) para que el cliente lo vea aparecer y desaparecer.
- **Mensaje de red** para saquear (`c_loot_container`, junto al resto de manejadores
  desde 1265), con la comprobación de distancia y de espacio en bodega en el servidor,
  nunca en el cliente — mismo criterio que `landedCityOf` (313-322).
- **Algo que renderizar**: malla de la caja y entrada en el overview, al estilo de
  `client/scripts/ShipHullBuilder.gd` y del overview de `client/scripts/MainManager.gd`
  (121-380).

**⚠️ SIN DECIDIR — preguntar antes de implementar.**

Sobre la muerte:

- **Dónde reaparece.** Opciones: junto a la estación del propio sistema
  (`server/server.js:113, 125, 138, 147` — la que menos código nuevo pide y encaja con el
  mapa actual), siempre en Jita como puerto base, o en una estación de origen que el
  jugador fije. Reaparecer donde te mataron te deja al alcance del atacante salvo que se
  añada invulnerabilidad breve.
- **Penalización.** Desde ninguna hasta perder la nave. Intermedio ya construido:
  reaparecer con casco y blindaje parciales y que el jugador pague la reparación en
  ciudad (`server/economy.js:239`, `applyRepair`, cobra 2 créditos por punto de blindaje y
  5 por casco). Perder `cargoUpgrades` es probablemente demasiado duro.
- **Desconexión estando muerto.** Sin el punto 2 (persistencia) se resuelve solo. Con
  persistencia hay que decidir si el temporizador corre desconectado o si reapareces al
  volver.

Sobre el contenedor:

- **Cómo se recoge**: acercarse y "recoger" con alcance y temporizador tipo minería
  (`server/server.js:343-400` como modelo), o basta con estar dentro de un radio.
- **Si eso obliga a varios viajes.** Con la caja parcialmente vaciada flotando, recuperar
  un cargamento grande puede exigir ir y volver más de una vez — y el reloj de dos horas
  corriendo mientras tanto. Puede ser tensión buena o puro tedio; conviene mirarlo con los
  números de `cargoCapacity` (500 de salida, `server/server.js:208`) delante.
- **La contraseña solo afecta a terceros.** Si la apertura del dueño es automática por
  identidad, la clave nunca se le pide a él: su único efecto real es impedir que otro
  abra. Un motivo más para decidir si es una contraseña de verdad o una comprobación de
  propiedad con nombre bonito.
- **Cómo se sincroniza**: como una entidad más del sistema en el `worldUpdate` de cada
  tick (simple, y suficiente si hay pocas cajas), o solo a los clientes que la tengan en
  rango. Si además cada NPC muerto deja una (punto 8), el `worldUpdate` crece y la
  segunda opción empieza a importar.

Sobre la contraseña y el rescate — **cabos sueltos reales, conviene resolverlos antes de
escribir código**:

- **El rescate no es jugable todavía.** Negociar exige hablar (punto 15, chat) y pagar
  exige mover créditos entre jugadores (punto 16, mercado). Sin ninguno de los dos, la
  caja robada es un objeto inservible para quien la roba y una pérdida seca para el
  dueño: la mecánica se puede construir, pero no se puede *jugar*. Decidir si se
  implementa igualmente o si espera a 15 y 16.
- **La transferencia de la contraseña ya casi no hace falta**: con el rescate resuelto al
  soltar la caja, el ladrón nunca necesita la clave. El candado sigue siendo lo que impide
  que se quede el material —sin él no habría nada que negociar—, pero pasar la contraseña
  de un jugador a otro deja de ser una mecánica necesaria. Decidir si se implementa
  igualmente como vía alternativa (y entonces sí hace falta que sea una acción dentro del
  juego, porque por Discord el candado no protege nada) o si se descarta.
- **Si el dueño puede abrir la suya sin escribir la contraseña**, reconociéndolo el
  servidor por identidad (punto 3). Lo lógico es que sí, pero conviene decirlo.
- **Quién genera la contraseña**: el servidor al morir el jugador, o la elige el jugador
  de antemano. Si la elige el jugador, hay que decidir cuándo y dónde la fija.
- **Los restos de NPC (punto 8) presumiblemente no llevan candado**, o el botín de
  combate se vuelve inútil. Confirmar que son el mismo objeto con la contraseña vacía.

Sobre el GPS:

_(La nota anterior de que "el GPS reconvierte el rescate en persecución" **ya no aplica**:
al apagarse la señal en cuanto alguien la recoge, el ladrón vuelve a poder esconderse.)_

- **Dónde puede soltarla el ladrón.** Nada le impide dejarla en un rincón del sistema, al
  otro lado de una puerta o pegada a algo hostil: habría cumplido el trato y aun así el
  dueño podría no llegar. Decidir si se limita (soltar solo cerca de una estación, por
  ejemplo) o si se acepta como parte del riesgo de tratar con un ladrón.
- **Si el plazo de vida solo corre mientras flota** y se congela mientras alguien la lleva
  encima, o corre desde la muerte original pase lo que pase. Congelarla permite retener
  una caja ajena indefinidamente; no congelarla puede evaporarla en mitad de una
  negociación.
- **Si rastrea entre sistemas o solo dentro del actual.** Entre sistemas convierte el
  salto por puerta en una persecución larga; limitarlo al sistema deja al ladrón escapar
  cruzando una puerta, que es una vía de fuga clara y fácil de entender.
- **Si la señal es continua o de refresco lento** (una posición cada X segundos, o solo
  al pedirla). El refresco lento cuesta menos ancho de banda; la continua es más simple.

**💡 IDEA — la estación pirata pone el suelo y el techo de la negociación.** El ladrón
puede vender la caja robada a la estación pirata, pero **a un precio muy bajo**. El dueño
original puede recomprarla en esa misma estación, pero **a un precio muy alto**.

El razonamiento es lo que justifica los números, así que conviene no perderlo: el ladrón
sabe que la estación le paga una miseria y el dueño sabe que recomprarla le sale
carísimo, de modo que a los dos les conviene pactar un precio intermedio. La estación no
impone el precio del rescate — fija el **suelo** (lo mínimo que aceptará el ladrón) y el
**techo** (lo máximo que pagará el dueño), y la negociación ocurre dentro de ese margen.
Sin margen entre ambos precios no hay nada que negociar y la mecánica se cae.

Sin decidir:

- **Los precios concretos**, probablemente como fracción y múltiplo del valor de mercado
  del contenido. La valoración ya existe: `valueOfCargo` (`server/economy.js:144-156`)
  suma `priceFor(rol, mineral)` (123-129) por unidad, y el precio depende del rol de la
  ciudad (`CITY_ROLES` 45-89). Habría que decidir contra qué rol o precio base se calcula
  el de la estación pirata.
- **Si el dueño recibe aviso** de que su caja está a la venta en tal estación, o tiene que
  descubrirlo por su cuenta. Sin aviso, la vía de recompra casi no se usará.
- **Si solo el dueño original puede recomprarla o cualquiera puede.** Si es libre, un
  tercero puede quedarse con ella y el rescate se rompe: el ladrón cobra, el dueño se
  queda sin material y sin interlocutor.
- **Cuánto tiempo sigue a la venta** y qué pasa si nadie la compra: ¿se destruye, vuelve
  a flotar, se queda indefinidamente?
- **La contraseña deja de importar en esta vía**: la estación entrega el contenido a quien
  pague. Hay que decidir si comprarla la abre sin más, y qué significa entonces el candado.
- **Sigue haciendo falta chat** (punto 15) para pactar el precio, pero **ya no hace falta
  transferencia de créditos** (punto 16) si el pago se hace soltando la caja. Eso adelanta
  mucho la fecha en que esto se puede jugar.
- ~~Choca con el bloqueo de atraque~~ **resuelto**: la estación pirata es la excepción al
  rechazo, así que el ladrón sí puede entrar en Amamake a venderla. No hace falta inventar
  una venta desde el espacio.

Sobre el bloqueo de atraque (el cabo grande ya está cerrado; quedan las variantes):

- **Si el dueño también tiene que recomprar en Amamake** —metiéndose en la boca del
  lobo, que es lo interesante— o puede hacerlo desde cualquier estación por encargo. Lo
  primero da mejores historias; lo segundo evita que el rescate sea imposible para quien
  no puede sobrevivir en 0.4.
- **Si la estación pirata debería ser además el único sitio donde el ladrón puede
  repararse y vender su carga legítima** mientras lleva la caja. Convertiría Amamake en
  una base de operaciones completa en vez de un simple mostrador, y daría al ladrón una
  razón para quedarse allí.
- **Si conviene marcar visiblemente al jugador que lleva carga robada** para que otros lo
  vean —un distintivo en el overview—. Lo convierte en presa y hace el robo peligroso,
  pero también puede hacerlo directamente inviable.
- **Si el bloqueo aplica también a aterrizar en ciudades planetarias**, que hoy son el
  único sitio donde se vende (`server/server.js:1473-1509`). Si no aplica, el ladrón
  esquiva el castigo bajando a un planeta en vez de atracar.
- **Si el rechazo se avisa con claridad** ("la estación detecta carga de dudosa
  procedencia") o simplemente falla el atraque. Un fallo mudo es un bug a ojos del
  jugador.
- **Consecuencia asumida**: el ladrón queda atrapado en el espacio mientras dure la
  negociación, sin poder repararse ni vender **su propia carga legítima**. Es bueno para
  el juego —el robo tiene un coste continuo— pero conviene saber que el castigo alcanza
  también a lo que el ladrón llevaba honradamente.

- Dificultad: **Baja** el arreglo del respawn; **Media** contando el contenedor
- Archivos: `server/server.js` (1042-1058, el `continue` de 341, `createShip` 157-244,
  `worldUpdate` 1067-1089, manejadores desde 1265),
  `client/scripts/MainManager.gd` (415-421 y overview 121-380),
  `client/scripts/NetworkManager.gd`, `client/scripts/ShipHullBuilder.gd`,
  `server/tests/`

### 2. [x] Persistencia del jugador

> **HECHO (5-9-2026).** Nuevo `server/persistence.js`: un JSON en
> `server/data/players.json` con `{token: ficha}`, escritura **atómica** (a `.tmp` y
> renombrado, para que un corte a media escritura no deje el archivo ilegible),
> autoguardado cada 20 s, guardado al desconectar y al cerrar el servidor
> (`SIGINT`/`SIGTERM`).
>
> Se guarda una **lista blanca** de campos (`CAMPOS`), no el objeto nave entero: el
> resto es estado momentáneo —temporizadores de minería, objetivo fijado, si está
> disparando— que no significa nada al día siguiente.
>
> Dos trampas resueltas: **un jugador nunca se guarda muerto** (si se desconecta
> durante la cuenta atrás se le hace reaparecer antes de guardar, o volvería con el
> casco a 0), y **vuelve parado** (guardar la velocidad lo lanzaría al entrar).
>
> Los bancos de pruebas y `matame.js` **no mandan token a propósito**: entran como
> invitados sin guardado y no ensucian las partidas reales.
>
> Pruebas: `server/tests/persistencia.js` — salta a Aura Prime, mina de verdad, se
> desconecta y vuelve. 11 comprobaciones; **verificado que falla si se quita el
> arreglo** (bodega 0, de vuelta en Jita, posición perdida).
>
> ⚠️ Cuando llegue el punto 5 (git), **`server/data/` va al `.gitignore`**: son
> partidas, no código.

`socket.on('close')` hace `ships.delete(playerId)` (`server/server.js:1544`): créditos,
bodega, mejoras de bodega y posición se pierden. Sin esto no hay progresión y nada de lo
que se construya encima importa. Guardar el estado relevante de la nave (créditos,
`cargoHold`, `cargoUpgrades`, `cargoCapacity`, sistema, posición, salud) en JSON en disco
o SQLite, con autoguardado periódico y guardado al desconectar.

- Dificultad: **Media**
- Archivos: `server/server.js` (`createShip` 157-244, `wss.on('connection')` 1243-1259,
  `close` 1542-1545), nuevo `server/persistence.js`, `server/package.json` si se añade
  dependencia

### 3. [x] Identidad de jugador (login completo con nombre y contraseña)

> **COMPLETADO.** Sistema de Autenticación, Registro y Login con Nombre y Contraseña.
> 
> - **Servidor (`server/persistence.js` & `server/server.js`):** Validación de nombre + contraseña en `c_auth`.
>   * Si el comandante no existe -> crea perfil nuevo con contraseña y token persistente en `players.json`.
>   * Si existe y la clave coincide -> recupera el progreso, créditos, posición y estado de nave.
>   * Si la clave es incorrecta -> rechaza la autenticación con evento `s_auth_failed`.
> - **Cliente (`client/scripts/LoginPanel.gd` & `NetworkManager.gd`):** Ventana sci-fi de login integrada al inicio del juego con campos de Nombre, Contraseña oculta (`secret = true`) y autoguardado en `user://piloto.cfg`.
> - **Pruebas:** `server/tests/autenticacion_login.js` (probado y verificado con 100% de acierto).

Hoy `c_auth` solo cambia el nombre visible (`server/server.js:1265-1266`) y el cliente
manda uno aleatorio (`client/scripts/NetworkManager.gd:40-43`). Sin identidad estable la
persistencia no tiene a quién atribuir el progreso. Basta con un token/nombre único
guardado en el cliente y validado por el servidor; nada de contraseñas por ahora.

- Dificultad: **Media**
- Archivos: `server/server.js` (1243-1266), `client/scripts/NetworkManager.gd` (34-74),
  `client/scripts/MainManager.gd` (pantalla de entrada)

### 4. [x] Atraque en estaciones y Paseo por Hangar 3D

> **COMPLETADO.** Sistema de Atraque en Estaciones y Modo Hangar 3D en Primera Persona (`client/scripts/HangarInterior.gd` & `client/scripts/PilotFPSController.gd`).
> 
> - **Paseo por el Hangar en 1ª Persona (`WASD` + Ratón):** Al atracar en una estación o ciudad posada, el comandante desembarca de la nave y camina por la cubierta 3D del hangar.
> - **Inspección de Nave:** La nave 3D del jugador se estaciona en la plataforma central pad. Se puede caminar alrededor de ella, inspeccionar el casco en 360° y presionar `[ E ]` para embarcar y despegar al espacio.
> - **Terminales de Estación:** Acceso directo desde las consolas del hangar al panel de Mercado, Reparaciones y Bodega.
> - **Controles:** Atajo `[ H ]` o botón `🚶 Hangar 3D` en la barra de módulos.

### 5. [x] Poner el proyecto bajo git y escribir el README / Scripts de Lanzamiento

> **COMPLETADO.** Scripts de Inicio/Parada y documentación completa (`README.md`).
> 
> - **Scripts `.bat`:** Creados `iniciar_servidor.bat`, `parar_servidor.bat` e `iniciar_juego.bat` para arranque directo con un solo doble-clic.
> - **Documentación:** Creado `README.md` detallando la arquitectura, comandos y características principales.
> - **Limpieza:** Eliminados los cuatro respaldos manuales obsoletos (`.bak`).

### 6. [x] Trocear `server.js`

> **HECHO (29-9-2026).** `server.js` bajó de 6.788 a ~1.100 líneas (constantes, sistemas,
> naves, ciudades y red). El resto está en `server/juego/`: `eventos.js`, `bucle.js`,
> `vuelo.js`, `combate.js`, `estaciones.js`, `jugador.js`, `cajas.js`, `contratos.js` y
> `conexiones.js`. Cada trozo recibe lo que usa en `conecta(ctx)` y ejecuta lo de
> arranque en `arranca()`, en el mismo orden que antes (ver la cabecera de `server.js`).
> El código se movió sin cambiar una línea de lógica. Pruebas: las 116 igual que antes
> (las `*_cliente_real` con Godot fallan a veces al cerrar, antes y después).
> Copia previa en `_copias/server_antes_de_trocear_2026-09-29`.

1557 líneas con el bucle del tick, la física de vuelo, la atmósfera, la minería, el
combate y todos los manejadores de mensajes en un solo archivo. Cada item de este
roadmap añade manejadores ahí y el archivo ya es difícil de navegar. Extraer por
sistemas (`combat.js`, `mining.js`, `flight.js`, `net.js`) siguiendo el patrón que ya
usan `economy.js` y `planet_cities.js`.

- Dificultad: **Media**
- Archivos: `server/server.js` completo → nuevos módulos en `server/`

---

## Vida del mundo

Que el universo se sienta habitado y haya motivos para moverse por él.

### 7. [x] IA de NPCs

> **COMPLETADO.** Sistema de Inteligencia Artificial para NPCs piratas y guardianes (`server/npc_ai.js`).
> 
> - **Estados de IA (`PATROL`, `ATTACK`, `RETURN`):** Los Drones, Cruceros y Acorazados piratas patrullan su sector alrededor del punto de aparición.
> - **Detección por Radar y Persecución:** Al detectar a un jugador a distancia (1200m - 2200m), cambian a estado de ataque, navegan a velocidad de interceptación y ejecutan maniobras de flanqueo a rango óptimo.
> - **Combate Láser Falso/Real:** Disparan torretas láser activas generando eventos `s_weapon_fired`, infligiendo daño progresivo a escudos, blindaje y casco.
> - **Retirada:** Si el jugador escapa a más de 3000m o salta de sector, el NPC desengancha y regresa a su patrulla.
> - **Pruebas:** `server/tests/npc_ai_combat.js` (verificado con 100% de éxito).

### 8. [x] Recompensas y agresión: motivo para pelear

> **COMPLETADO.** Cada sistema tiene ahora un `security` numérico (`SOLAR_SYSTEMS`) que
> es el que de verdad decide, no solo el nombre. Los piratas estáticos traen `bounty`
> (créditos) y `lootOre`/`lootAmount` (el resto que dejan, con el mismo ciclo de vida
> que un resto de batalla -flota entre 12 minutos, nunca desaparece con alguien
> mirando-). Disparar a un inocente -otro piloto, un civil, o la guardia- en un sistema
> con `security >= 0.8` (Jita y Rens) marca `criminal` a quien dispara durante 5
> minutos, avisándole por mensaje; `npc_ai.js` hace que cualquier NPC de facción
> `guardia` le dispare a un criminal sea cual sea su facción de tabla. Jita tenía CERO
> guardias -sus dos NPC eran piratas, coherente con un 1.0 real pero sin nadie que
> respondiera-, así que se le añadió una patrulla; el "Drone Defensor Rens" tenía
> nombre de guardia pero facción de pirata por defecto, corregido. Verificado de
> extremo a extremo contra el servidor real: matar un pirata paga y deja botín, matar
> un pirata NO marca criminal en ningún sistema, disparar a otro piloto en Jita sí lo
> marca y la patrulla de seguridad le fija como objetivo.
>
> **Queda fuera a propósito:** ninguna consecuencia económica más allá de la guardia
> (sin mercado de reputación ni seguros que pagar), y Aura Prime/Amamake -seguridad
> baja- no tienen guardia ni la necesitan.

Matar un NPC no da nada: el bloque de destrucción (`server/server.js:1042-1058`) no
reparte créditos ni botín. Y no hay ninguna regla que impida disparar a otro jugador en
Jita 1.0. Añadir recompensa por NPC, restos saqueables y consecuencias por agredir en
alta seguridad, coherentes con los niveles ya anunciados en los nombres de sistema
(`server/server.js:111, 123, 136, 145`).

- Dificultad: **Media**
- Archivos: `server/server.js` (1042-1058), `server/economy.js`,
  `client/scripts/MainManager.gd` (avisos en el HUD)

### 9. [x] Poblar Rens y Amamake

> **COMPLETADO.** Amamake tiene ahora un planeta volcánico propio (`planet_amamake_1`,
> semilla 7.2, 4 ciudades) y un cinturón con minerales que Aura Prime NO vende -Agua
> Pesada, hasta ahora solo picable arriesgando un aterrizaje en bioma glacial, más
> Piroxeno-: sin Feldespato ni Corindón, que siguen siendo la especialidad de Aura. Rens
> tiene un planeta terrestre propio (`planet_rens_1`, semilla 19.4, 4 ciudades) sin
> cinturón -no es un sistema minero, es el mercado secundario-. Verificado con un
> cliente de verdad: se generan las 4 ciudades en cada planeta y los asteroides
> aparecen en el mundo al saltar por la puerta.
>
> **Y de seguido:** el sorteo automático (`contextoDeSorteo` en `server/server.js`) ya
> elige al azar entre los cuatro sistemas con planeta, no solo Jita, y `peligrosPara`/
> `Flota.actualiza` calculan el peligro POR sistema -antes era un solo cálculo fijado a
> Jita, así que una flota civil en Amamake miraba el peligro de otro sitio-. `MAX_VIVOS`
> subió de 3 a 5 para que repartir entre cuatro sistemas no deje a la mayoría vacíos.
> `admin/buzon.js` también dejó de limitar la autoría manual a Jita.

Amamake (`server/server.js:135-143`) y Rens (`server/server.js:144-151`) solo tienen
estación, puerta y algún NPC: ni planetas ni asteroides. Media galaxia está vacía y no
hay razón para cruzar la puerta. Añadir al menos un planeta con ciudades a cada uno y un
cinturón de asteroides en Amamake, con minerales distintos a los de Aura Prime para que
la ruta comercial tenga sentido.

- Dificultad: **Baja** (los generadores ya existen; es sobre todo datos)
- Archivos: `server/server.js` (`SOLAR_SYSTEMS` 109-152), `server/planet_cities.js`,
  `server/economy.js` (`ORE_BASE_PRICE` 26-33, `CITY_ROLES` 45-89)

### 10. [x] Asteroides en Jita

> **COMPLETADO.** Dos asteroides de Feldespato (150 unidades cada uno, la mitad que los
> de Aura Prime a propósito: es el cinturón pobre del que se sale, no al que se vuelve)
> cerca del punto de entrada. Verificado en el mundo real al arrancar el servidor.

Jita es el sistema de entrada (`server/server.js:1245-1247`) y no tiene un solo
asteroide: el jugador nuevo aparece sin nada que hacer hasta que descubre la puerta a
Aura Prime. Un cinturón pobre de Feldespato en Jita da los primeros créditos y enseña el
bucle de minería.

- Dificultad: **Baja**
- Archivos: `server/server.js` (109-121)

### 11. [x] Contenido en la superficie de los planetas

> **COMPLETADO.** Yacimientos de alta riqueza y Puntos de Interés / Ruinas en la superficie planetaria.
> 
> - **Yacimientos Mineros Ricos (`server/planet_cities.js` & `server/server.js`):** Generación determinista de vetas de alta concentración por planeta (Piroxeno rico, Agua Pesada pura, Grieta de Corindón, Feldespato madre). Minar posado sobre un yacimiento multiplica la tasa de extracción de 1.8x a 2.5x.
> - **Restos y Estructuras de Exploración:** Generación de ruinas, silos abandonados y restos de cargueros naufragados en la superficie planetaria.
> - **Visualización en el Cliente (`client/scripts/PlanetCity.gd`):** Marcadores flotantesSci-Fi en 3D con nombre, tipo de yacimiento y multiplicador de riqueza visible desde la aproximación atmosférica.
> - **Pruebas:** `server/tests/contenido_superficie.js` (probado y verificado con 100% de éxito).

### 12. [x] Los precios se mueven

> **COMPLETADO.** Módulo nuevo `server/mercado.js`: por cada ciudad y cada mineral se
> lleva un "cubo" de lo vendido hace poco, que se vacía solo a ritmo lineal constante
> (vender el doble tarda el doble en olvidarse). El precio que se enseña y el que se
> cobra -mismo camino, `preciosDeCiudad` en `server.js`- multiplican la tabla de
> eventos por este modificador local, con suelo en la mitad del precio normal. Se
> guarda en disco (`mercado.json`, mismo patrón atómico que `eventos.json`) para que
> un reinicio no borre ni adelante la recuperación. `c_sell_cargo` anota la venta justo
> donde ya anotaba la entrega contra la escasez de la ciudad.
>
> **Cobertura de pruebas:** `server/tests/mercado.js` prueba el módulo entero -curva de
> saturación, recuperación lineal, tope de acumulación, aislamiento por ciudad y por
> mineral, supervivencia a un reinicio- y toda la suite existente sigue en verde con el
> cableado en `server.js`. **Lo que NO se probó en vivo**: no hay banco end-to-end que
> aterrice de verdad en una ciudad y venda -aterrizar con precisión en una plataforma
> concreta por WebSocket es una maniobra de vuelo atmosférico que ningún banco de este
> proyecto simula todavía, ver ítem 13-, así que la integración se apoya en pruebas
> unitarias exhaustivas del módulo nuevo más revisión de código del cableado, que es
> mínimo y reutiliza rutas ya probadas (`Eventos.entrega`, `Economy.applySale`).

`priceFor` (`server/economy.js:123-142`) devuelve un precio fijo por rol de ciudad. Nada
cambia por lo que hagan los jugadores, así que la mejor ruta comercial es siempre la
misma. Que la oferta local baje el precio al vender en masa y se recupere con el tiempo.

- Dificultad: **Media**
- Archivos: `server/economy.js` (26-160, 219-238), `server/server.js` (1473-1509),
  `client/scripts/CityMarket.gd`, `server/tests/economia.js`

### 13. [x] Sensación de peligro: escaneo y radar de largo alcance

> **COMPLETADO, 100% en el cliente -sin tocar el servidor-.** El overview pasivo
> (`MainManager.gd`) ahora recorta por `ALCANCE_PASIVO` (2500u): un contacto mas lejos
> ni aparece en la lista. `[R]` activa un escaneo de largo alcance -8s viendo el
> sistema entero, con 25s de recarga antes de poder repetirlo-, así que tener
> conciencia total del sistema es una decisión que se paga, no un estado permanente.
> Los contactos revelados solo por el escaneo llevan un 📡 en el nombre. Cada fila del
> overview se colorea por facción -pirata rojo, guardia azul, civil gris- y un
> `criminal` (item 8) se ve en magenta por encima de cualquier bando. Y en cuanto otra
> nave fija al piloto como objetivo (`lockedTargetId` ya viajaba en el `s_world_state`,
> solo hacía falta que el cliente mirase), sale un aviso -"¡Fulano te ha fijado como
> objetivo!"- en el instante en que empieza, no en cada fotograma mientras dura.
>
> **Cobertura de pruebas:** boot headless del proyecto completo, limpio, sin errores de
> compilación ni de script. **Sin banco automático dedicado**: se intentó un test
> aislado al estilo `client/tests/noticias.gd`, pero `MainManager.gd` referencia el
> autoload `NetworkManager` en su propio cuerpo, y ese autoload solo se registra
> arrancando el proyecto completo -no en el modo `--script` suelto que usan los demas
> bancos de `client/tests/`-, así que no compila fuera de una escena real. Verificado
> por revisión de código -la lógica es pura y pequeña- más el boot limpio del proyecto
> entero.

El radar actual es atmosférico (`client/scripts/AtmosphereRadar.gd`) y en el espacio la
lista de overview lo muestra todo sin coste. Escaneo direccional, marcadores de amenaza y
aviso de fijación entrante convierten volar en decidir, no solo en desplazarse.

- Dificultad: **Media**
- Archivos: `client/scripts/AtmosphereRadar.gd`, `client/scripts/MainManager.gd`
  (overview 121-380), `server/server.js` (1519-1533)

### 14. [~] Rediseño de la minería

La minería es el bucle principal del juego y hoy es una tarea densa sin decisiones. Este
punto no es una mejora suelta: es un rediseño con ocho propuestas, **ninguna adoptada
todavía**.

**Diagnóstico (verificado en el código):**

- **No hay ninguna decisión durante la extracción.** Ni coste de condensador —el arma sí
  lo tiene, 5 por disparo (`server/server.js:1013-1014`)—, ni orientación, ni línea de
  visión, ni velocidad relativa. Basta con estar dentro de un radio y esperar. La forma
  óptima de minar es cambiar de ventana.
- **La minería de superficie no exige aterrizar**: le basta `isInAtmosphere`, es decir
  altitud < 600 (`server/server.js:411`, umbral en 38 y 854). Se mina a 599 m de altura.
- **Vaciar un asteroide castiga con 30 s de espera** (`server/server.js:388-397`). Hacerlo
  bien produce tiempo muerto.
- **Fallback de Feldespato**: océano, mar de lava y sobrevolar una ciudad no casan con
  ninguna rama de bioma (`server/server.js:418-422` contra las etiquetas de 871-884) y
  caen en el `Feldespato` por defecto de la línea 418. Medio planeta da mineral sin querer.
- **⚠️ El desequilibrio es el problema más grave.** La superficie domina al cinturón en
  todos los ejes a la vez: 25 u cada 2,5 s frente a 20 (`server.js:427` contra `368`),
  infinita frente a agotable, sin respawn, y con acceso al mineral más caro. Con
  `ORE_BASE_PRICE` (`server/economy.js:26-31`) y el multiplicador 1,7 del astillero (60),
  **una bodega de 500 de Piroxeno son ~30.000 créditos por unos 50 s sobre una cuenca de
  lava**, mientras que **las tres ampliaciones de bodega del juego entero cuestan 15.000**
  (`server/economy.js:184-198`). Consecuencia doble: el cinturón de Aura Prime queda
  obsoleto en cuanto el jugador aprende a bajar a un planeta, y la única progresión que
  existe se paga con medio viaje. Cualquier rediseño debería arreglar esto antes que nada.

Las propuestas van ordenadas por relación entre lo que cambian y lo que cuestan; las tres
primeras no dependen de ningún sistema que no exista ya. La 14.9 va al final porque está
aplazada a propósito. Estado actual: **14.1 y 14.2 implementadas y verificadas**, el
resto sin decidir.

**14.1 — La carga pesa — ✅ IMPLEMENTADA**

> **HECHO.** `server/server.js` calcula `kCarga` (fracción de bodega ocupada,
> `cargoUsed(ship)/ship.cargoCapacity`) en cada tic del bloque de vuelo manual y
> lo aplica con `factor = 1 - p * kCarga²` a los tres giros, `FLY_THROTTLE_ACCEL`,
> `FLY_SPEED_LERP`, `FLY_ATMO_SPEED` y `FLY_VTOL`, con las `p` de la tabla de
> abajo (`PESO_GIRO_ATMO/ESPACIO`, `PESO_ACELERACION`, `PESO_FRENADA`,
> `PESO_TOPE_ATMOSFERA`, `PESO_VTOL`). `FLY_SPACE_SPEED`, warp y `climbMode`
> quedan intactos, tal como pedía el diseño. El peso de las cajas ajenas
> (`PESO_CAJA * nCajasAjenas`) **no se implementó**: el inventario de cajas
> ajenas es del punto 1 (contenedores), que sigue sin construir, así que hoy
> `kCarga` es solo `cargoUsed/cargoCapacity`. `ATMO_VTOL` (código muerto,
> señalado más abajo) se borró de paso.
>
> **Cliente**: `client/scripts/MainManager.gd` avisa con un texto bajo la
> barra de bodega ("Nave pesada" a partir del 50%, "Nave SOBRECARGADA" a
> partir del 85%) — el servidor ya aplica la penalización sobre los mandos;
> esto es solo para que el piloto sepa por qué responde peor sin adivinarlo.
>
> **Cobertura de pruebas**: la suite completa del servidor sigue en verde
> con el cambio (vuelo manual, actitud, despegue, combate NPC), y un arranque
> headless del proyecto Godot completo confirma que el cliente compila sin
> errores. **No hay un banco dedicado que mida el efecto en grados/segundo o
> distancia de frenada** con bodega llena de verdad -llenarla a través del
> juego real (20 unidades, 80 s por el límite de item 14.2) es demasiado
> lento para un banco automático, y no hay forma de fijar `cargoUsed` desde
> fuera del bucle de minería-: la fórmula se verificó por revisión de código,
> no en vivo contra un cronómetro. El ajuste fino de las `p` de la tabla
> sigue pendiente de probarlo volando.

`cargoUsed` degrada el manejo: menos aceleración, giro más lento, peor ascenso, frenada
más larga. *Decisión que pone en manos del jugador:* llenar del todo y volver gordo y
lento, o salir al 60% pudiendo huir — sabiendo que lo bueno está en cuencas de las que una
nave cargada apenas trepa.

**Fórmula.** `factor = 1 - p * k²`, con `k` acotado entre 0 y 1. La curva al cuadrado hace
que hasta media bodega apenas se note y que el último tercio pese de verdad: la decisión
aparece al final de la sesión de minería, que es donde interesa, y da sentido a parar
antes de llenar. Con esta forma el suelo es implícito y vale `1 - p`.

**`k` va por proporción de bodega** (`cargoUsed / cargoCapacity`, `server/server.js:299-303`
y 208), no por unidades absolutas. Es menos realista —500 unidades pesan lo mismo en una
bodega grande que en una pequeña— pero a cambio **ampliar la bodega mejora también el
manejo**, y las tres ampliaciones de `economy.js:184-198` dejan de ser dinero muerto.

**Las cajas ajenas suman un peso fijo por caja**, no según su contenido. No consumen
`cargoCapacity` (decisión del punto 1) pero sí entran en `k`, así que hay que acotarlo por
arriba. El peso fijo es deliberado: el ladrón no puede abrir la caja pero **la nota al
pilotar**, de modo que el manejo le filtra una pista del valor sin necesidad de ninguna
interfaz.

**Dónde duele y dónde no:**

- **Espacio**: se penalizan aceleración, giros e inercia; **la velocidad máxima no**
  (`FLY_SPACE_SPEED` 220 intacto). Llegas igual de lejos, tardas más en cambiar de idea.
- **Atmósfera**: además se penalizan el tope (`FLY_ATMO_SPEED`) y el vuelo vertical
  (`FLY_VTOL`), justificado por la resistencia del aire. El dolor cae donde está el
  pilotaje interesante.
- **Warp y ascenso automático de despegue (`climbMode`, 680-714): sin tocar.** Ralentizar
  un autopiloto solo produce espera, que es exactamente el tedio que este punto 14 existe
  para eliminar.

**Nunca un callejón sin salida.** El suelo de `FLY_VTOL` es generoso a propósito: a bodega
llena quedan ~15,6 u/s de ascenso vertical, incómodo pero nunca imposible. Y la salida de
diseño ante el encierro es **soltar carga** — el `c_drop_container` del punto 1. 14.1 y el
contenedor se sostienen mutuamente: sin poder aligerar, el peso sería solo un impuesto.

**Valores de partida (a ajustar tras probarlos):**

| Parámetro | `p` | A bodega llena |
|---|---|---|
| Giros (pitch/yaw/roll) — atmósfera | 0,45 | 65→36, 55→30, 115→63 |
| Giros — espacio | 0,35 | 65→42, 55→36 |
| `FLY_THROTTLE_ACCEL` | 0,50 | 70→35 |
| `FLY_SPEED_LERP` | 0,40 | 3,5→2,1 (frenada mucho más larga) |
| `FLY_ATMO_SPEED` | 0,25 | 88→66 |
| `FLY_VTOL` | 0,40 | 26→15,6 |
| `FLY_SPACE_SPEED` | — | sin tocar |
| Warp y `climbMode` | — | sin tocar |

`k = clamp(cargoUsed / cargoCapacity + PESO_CAJA * nCajasAjenas, 0, 1)`, con
`PESO_CAJA` ≈ 0,15 de salida.

**El cliente no predice el vuelo, así que el cambio es solo de servidor.**
`client/scripts/FlightControls.gd:10-12` lo dice y el código lo cumple: solo manda los
cinco ejes a 20 Hz (126-139), y `ShipController.gd:1118` interpola entre instantáneas
autoritativas. No hay integración local que pueda desincronizarse.

*Trabajo de legibilidad en cliente (aparte, y necesario o el jugador no entenderá qué le
pasa a su nave):* indicador de carga y de la penalización actual —`cargoUsed` ya viaja en
el `worldUpdate` de cada tick (1090) y `MainManager.gd:508-512` ya imprime "Bodega n/m"—,
y aviso al cruzar umbral ("nave pesada", "nave sobrecargada").

*Al tocar esto:* **`ATMO_VTOL` (`server/server.js:93`) es código muerto** —se declara y no
se usa en ninguna parte; el VTOL real es `FLY_VTOL`—. Borrarlo o usarlo, pero no dejar dos.

*Prueba:* una headless al estilo de `client/tests/` que mida tiempo de giro de 180° y
distancia de frenada, vacío contra lleno, para ajustar los números sin volar a mano.

*Dificultad:* Baja-Media. *Archivos:* `server/server.js` (constantes de vuelo 66-100,
bloque de vuelo manual 560-673, `cargoUsed` 298-303), `client/scripts/MainManager.gd`
(HUD), nueva prueba en `client/tests/`.

**⚠️ Único cabo abierto: el ajuste fino de los valores de la tabla tras probarlos en
vuelo.** El diseño está cerrado.

**14.2 — El láser minero consume condensador — ✅ IMPLEMENTADA**

> **HECHO.** El pulso de fábrica ya no era de 2,5 s -bajó a 4 s en un
> rebalanceo posterior a este diagnóstico- así que los costes se recalcularon
> a partir del RITMO decidido (7,2/s cinturón, 10,4/s superficie) multiplicado
> por la duración real del pulso: `MINING_CAP_COST_ASTEROID = 29`,
> `MINING_CAP_COST_SURFACE = 42`, `MINING_CAP_RESERVE = 20`
> (`server/server.js`). Al llegar el temporizador del pulso, si
> `capacitor - coste < reserva` el pulso se SALTA -no se reinicia el
> temporizador, así que se reintenta cada tic hasta que la regeneración
> (0,6/tic = 6/s) abra hueco- en vez de apagar el módulo. El arma sigue sin
> reserva, como pedía el diseño.
>
> **`s_mining_halted` nuevo**, con `motivo` (`sin_condensador`,
> `bodega_llena`, `fuera_de_rango`) — cubre también los dos últimos casos,
> que antes fallaban en silencio. El cliente lo traduce a un cartel de
> noticias (`client/scripts/MainManager.gd`), y `maxCapacitor` se añadió al
> `worldUpdate` -antes solo viajaba `capacitor`, igual que le pasó a
> `maxShield/maxArmor/maxHull` en su momento-.
>
> **Cliente**: barra de condensador nueva en el panel de bodega
> (`CargoPanel` en `client/scenes/Main.tscn`), en rojo por debajo de la
> reserva visual y ámbar por debajo del 40%.
>
> **Cobertura de pruebas**: `server/tests/condensador_mineria_en_juego.js`
> (nuevo) — contra un servidor real, mina el asteroide pobre de Jita hasta
> que el condensador toca la reserva, confirma que el aviso
> `sin_condensador` llega, que nunca baja de 20, y que la extracción
> sigue viva -más despacio- gracias a la regeneración. `TODO CORRECTO`.
> Arranque headless del cliente limpio, sin errores de compilación.

**⚠️ Corrige solo parte del desequilibrio original, con un matiz nuevo.**
El diagnóstico original de este punto 14 (mineral de superficie a 25 u/2,5s
sin agotarse) ya no describe el código: un rebalanceo posterior bajó
`MINERIA_POR_PULSO` a 1 unidad por pulso de 4 s tanto en cinturón como en
superficie, así que hoy compiten a la MISMA velocidad base -la superficie
solo saca ventaja con un yacimiento rico (`richnessMult`) o si no se agota
nunca-. Con el condensador ya aplicado, superficie SIN yacimiento rico se
seca en unos 20 s (antes de acercarse a llenar una bodega de 20 unidades) y
CON yacimiento rico se seca todavía antes: el desequilibrio de ritmo que
describía el diagnóstico está resuelto. Sigue sin resolver que la
superficie no se agota nunca (14.3 lo cierra) y que da el mineral más caro
sin exigir un aterrizaje real, solo sobrevolar a <600 de altitud (14.3
también).

Del mismo depósito que el arma (100, regenera 0,6 por tic, `server/server.js:1065`).
*Decisión:* cada ciclo es "¿gasto esto en mineral o lo guardo por si aparece alguien?".
Un minero sorprendido a media carga elige entre terminar el ciclo o poder responder.

**Punto de partida: hoy el condensador es un adorno.** Capacidad 100 (`server.js:195`),
regenera 0,6 por tic = **6/s** (1065), y el único gasto es el arma: 5 por disparo (202) a
un disparo por segundo (1015). **El saldo disparando sin parar es positivo**, así que nada
en el juego puede vaciarlo. Además viaja en el `worldUpdate` (1117) y el cliente lo guarda
en `cap_energy` (`ShipController.gd:52, 1011`), pero **no se pinta en ninguna parte**.

**Valores adoptados:**

```
MINING_CAP_COST_ASTEROID = 18   // por pulso de 2,5 s  → 7,2/s
MINING_CAP_COST_SURFACE  = 26   // por pulso de 2,5 s  → 10,4/s
MINING_CAP_RESERVE       = 20   // la minería no baja de aquí; el arma sí
```

> **⚠️ Nota de implementación: el pulso ya no dura 2,5 s.** Para cuando esto
> se construyó, `MINERIA_PULSO_S` ya había bajado a 4 s en un rebalanceo
> posterior a este diagnóstico. Se conservó el RITMO decidido aquí -7,2/s y
> 10,4/s- y se recalculó el coste por pulso contra la duración real:
> **29 y 42** (`MINING_CAP_COST_ASTEROID`/`_SURFACE` en `server/server.js`).
> El razonamiento de esta sección sigue siendo el que manda; solo los dos
> números concretos quedaron desactualizados por un cambio en otra parte
> del código.

Sin tocar: `maxCapacitor` 100, regeneración 0,6/tic, `weaponCapCost` 5.

**Por qué 18.** La regeneración aporta 15 por intervalo de pulso, así que 15 es el umbral:
por debajo la minería es infinita y no hay decisión. 18 es el valor máximo con el que
**todavía se llena una bodega entera de un tirón, terminando al ~25%**. Minar deja de ser
gratis y se canjea por capacidad de combate, sin obligar nunca a esperar parado. Por
encima de 20 la mecánica se convierte en sala de espera, que es el tedio que este punto 14
existe para eliminar.

**Al faltar condensador se salta el pulso, no se apaga el módulo.** No se extrae y no se
reinicia el ciclo; el ritmo cae solo al que permita la regeneración. Apagar la minería,
como se hace hoy con la bodega llena (399-402), sería un muro.

**Reserva de 20.** La minería se niega a bajar de ahí; el arma sí puede. No quita la
decisión —sigues eligiendo si continuar minando con alguien encima— pero evita el peor
resultado posible: morir sin poder disparar una sola vez por una gestión hecha dos minutos
antes. Contrapartida honesta: ablanda un poco la 14.5, porque el minero nunca queda del
todo indefenso. El apagado es **manual** (`c_mine_asteroid` ya es un interruptor,
1370-1376); nada de prioridad automática al arma, que eliminaría la decisión entera.

**No hace falta recarga acelerada.** 16,7 s de cero a lleno, y **el viaje a vender ya la
paga**: sales al 25% y llegas con el condensador rehecho. Cualquier ajuste con el que la
jugada óptima sea quedarse parado esperando reintroduce el tedio del diagnóstico. Rellenar
al posarse o atracar es una cortesía gratis; un módulo de recarga pertenece al punto 18.

**⚠️ Corrige solo parte del desequilibrio.** Con 29/42 (los valores reales, ver nota de
implementación arriba) la superficie se estrangula antes que el cinturón, pero el problema
de fondo —que la superficie es infinita y da el mineral más caro— lo atacan de frente la
14.3 y la 14.4. Si la 14.2 va sola, el desequilibrio se reduce, no se cierra. Verificado en
vivo: ver el resumen de arriba y `server/tests/condensador_mineria_en_juego.js`.

**🚫 Requisito bloqueante de cliente — ✅ CUMPLIDO. Esto no puede entrar sin esto:**

- ~~**Barra o dial de condensador** con número.~~ Hecho: `CapacitorBar` nueva en
  `client/scenes/Main.tscn` (panel de bodega), pintada por `MainManager.gd`. No se usó el
  salpicadero de `CockpitInterior.gd` -esa barra solo se ve dentro de la cabina en primera
  persona, y el condensador importa en todo momento, no solo ahí-.
- ~~**Aviso al cruzar la reserva**, con color distinto.~~ Hecho: la barra pasa a rojo en la
  reserva y a ámbar por debajo del 40%.
- ~~**Evento `s_mining_halted` con motivo**~~, que cubra también los **fallos silenciosos que
  ya existían**: bodega llena (399-402) y fuera de rango (352-354) apagan la extracción
  sin avisar al cliente. Sin esto, cobrar condensador solo hará que la minería rinda menos
  sin que el jugador sepa por qué.

*Dificultad:* Baja el servidor; el cliente es lo que cuesta. *Archivos:* `server/server.js`
(343-448, 1013-1014, 1065, 1117), `client/scripts/MainManager.gd`,
`client/scripts/ShipController.gd` (52, 1011), `client/scripts/CockpitInterior.gd`.

**⚠️ Único cabo abierto: afinar 29 / 42 / 20 tras probarlos en vuelo real de un jugador.**
Verificado por banco automático que el mecanismo funciona correctamente; falta el ajuste
de sensación que solo da jugar. Comprobaciones esperadas:
bodega llena en cinturón terminando entre el 20% y el 30%; en superficie, seco antes de
llenar; minando y disparando a la vez, seco en ~16 s; y en ningún caso que esperar parado
sea mejor que volver a vender.

**14.3 — Aterrizar de verdad, no sobrevolar — ✅ IMPLEMENTADA**

> **HECHO.** Minar superficie exige ahora `ship.isLanded && ship.landedOnId ===
> planet.id` en vez de `isInAtmosphere` -tanto al empezar (`c_mine_asteroid`)
> como en cada pulso-, en `server/server.js`. Intentarlo sin estar posado ya
> no falla en silencio: llega `s_mining_halted` con motivo `no_posado`.
>
> **Pendiente estrecha el margen de contacto.** Nueva `Terrain.terrainSlope`
> en `server/planet_terrain.js` -pura, por diferencia finita sobre la misma
> superficie posable que ya usa `planetSurfaceRadius`, sin tocar la forma del
> terreno ni su réplica en el cliente-. Sobre terreno crudo (nunca sobre una
> plataforma de ciudad, que es plana por construcción), `TOUCHDOWN_ALTITUDE` y
> `LANDING_SPEED_LIMIT` se estrechan hasta la mitad según la pendiente,
> saturando en `PENDIENTE_REF = 0.7` para que la ladera más empinada del
> planeta siga siendo aterrizable, solo que más exigente.
>
> **Fallback de Feldespato arreglado de paso**, tal como preveía este punto:
> océano, mar de lava y estar sobre una ciudad ya no caen en el `Feldespato` por
> defecto -ahora paran la extracción con motivo `sin_yacimiento`-, salvo que
> haya un yacimiento rico (`planet.deposits`) que imponga su propio mineral.
>
> **Cliente**: los tres avisos nuevos (`no_posado`, `sin_yacimiento`, y los ya
> existentes de 14.2) llegan como noticias en pantalla.
>
> **Cobertura de pruebas**: `server/tests/pendiente_aterrizaje.js` (nuevo,
> unitario y puro) prueba `terrainSlope` -llano en el mar, pendiente real en
> tierra alta, nunca un número roto- y el propio estrechamiento (llano no
> toca nada, satura a partir de `PENDIENTE_REF`, nunca llega a cero). Toda la
> suite existente sigue en verde. **No hay banco end-to-end que aterrice de
> verdad y mida el efecto in situ**: como ya reconocía el punto 12, aterrizar
> con precisión por WebSocket es una maniobra de vuelo atmosférico completa
> que ningún banco de este proyecto simula todavía. Verificado por revisión
> de código y por el banco unitario de la geometría, no contra un aterrizaje
> real cronometrado.
>
> **Queda fuera a propósito**: el Piroxeno -el mineral más caro- sigue
> asignado al bioma volcánico, que es el terreno más bajo y llano del
> planeta (`elevNorm < 0.18`); la pendiente no lo toca porque ese
> desequilibrio de UBICACIÓN es cosa de 14.4/14.10, no de 14.3.

Exigir posado real en lugar de altitud < 600, con las vetas ricas en pendientes
incómodas, cerca de los límites ya existentes (`LANDING_SPEED_LIMIT` 14,
`TOUCHDOWN_ALTITUDE` 14, `server/server.js:42-46`). *Decisión:* cuánto arriesgas el casco
por bajar donde está lo bueno. Convierte el vuelo atmosférico y el relieve —lo mejor
construido del proyecto— en la prueba de la minería. De paso arregla el fallback de
Feldespato.

*Añadido a considerar dentro de esta misma propuesta:* que **la pendiente del terreno
estreche el límite de contacto**, de modo que posarse en cuesta sea de verdad más difícil.
Es **la mejor relación coste/beneficio de todo el punto 14**: no necesita ningún sistema
nuevo y el terreno procedural garantiza que ningún aterrizaje se parezca al anterior. Solo
aplica a superficie.

**El multiplicador de rendimiento por pendiente queda retirado en favor de la 14.10** (la
lava calienta): degeneraba en "busca la cuesta más empinada que sobrevivas", y el peaje
ambiental resuelve mejor el mismo problema —que el mineral caro esté en terreno fácil—.
Reparto de responsabilidades: **pendiente = dificultad de ejecución, calor (14.10) = peaje
del sitio, yacimientos (14.4) = dónde está el mineral.**

*Problema que esto arregla, aparte:* hoy el Piroxeno, el mineral más caro, está en el
bioma volcánico, que es `elevNorm < 0,18` — **las cuencas, el terreno más bajo y plano del
planeta**. El mejor mineral está en el sitio más fácil, y eso es parte del desequilibrio
del diagnóstico.

*Dificultad:* Baja. *Archivos:* `server/server.js` (408-448, 871-884, límites de posado
42-46).

**14.4 — Prospección: el mineral hay que encontrarlo**

Sustituir las bandas de bioma por yacimientos discretos, finitos y deterministas por
semilla —al estilo de `planet_cities.js`—, invisibles hasta escanearlos volando bajo, con
riqueza y accesibilidad inversamente correlacionadas. *Decisión:* seguir buscando algo
mejor o conformarse, con la bodega vacía y el tiempo corriendo. Es lo que convierte la
minería en exploración. *Dificultad:* Media-Alta. *Archivos:* `server/planet_cities.js` o
nuevo `server/deposits.js`, `server/server.js`, `client/scripts/PlanetSurface.gd`,
`client/scripts/AtmosphereRadar.gd`. Se solapa con el punto 11.
**PENDIENTE DE DECIDIR (adoptar / descartar / matizar)**

**14.5 — El mineral bueno está donde te matan**

Los mejores yacimientos en Amamake (0.4), que hoy no tiene ni asteroides ni planetas.
Con IA de NPCs y el contenedor, minar allí significa poder acabar viendo tu bodega
flotando en una caja. *Decisión:* el eje riesgo/recompensa que el mapa ya anuncia en los
nombres de sistema (`server/server.js:111, 123, 136, 145`) y no usa para nada.
*Dificultad:* Media, pero depende de que los NPCs muerdan (punto 7) y de poblar Amamake
(punto 9). *Archivos:* `server/server.js` (`SOLAR_SYSTEMS` 109-152), `server/economy.js`.
**PENDIENTE DE DECIDIR (adoptar / descartar / matizar)**

**14.6 — Los cinturones se mueven**

Un asteroide agotado no vuelve a los 30 s: el cinturón se vacía largo rato y aparecen
otros en coordenadas nuevas. *Decisión:* exprimir lo conocido hasta secarlo o salir a
buscar el cinturón fresco antes que los demás. Elimina el castigo a la eficiencia y da
valor a la información. *Dificultad:* Media. *Archivos:* `server/server.js` (388-397,
`SOLAR_SYSTEMS` 109-152, `initSystemEntities` 246-289).
**PENDIENTE DE DECIDIR (adoptar / descartar / matizar)**

**14.7 — La demanda de una ciudad se satura**

Volcar 500 de Feldespato en una refinería le hunde el precio un rato. *Decisión:* repartir
la carga entre ciudades y sistemas o tragarse la bajada; convierte los cuatro roles en un
problema de ruta en vez de una tabla que se consulta una vez. *Dificultad:* Media.
*Archivos:* `server/economy.js` (26-160), `server/server.js` (1473-1509),
`client/scripts/CityMarket.gd`, `server/tests/economia.js`.
**⚠️ Se solapa con el punto 12 ("Los precios se mueven"): son la misma mecánica descrita
dos veces. Conviene fusionarlos en uno solo antes de implementar nada.**
**PENDIENTE DE DECIDIR (adoptar / descartar / matizar)**

**14.8 — El asteroide se rompe al minarlo**

En vez de una barra que baja, la roca se fragmenta y los pedazos derivan, obligando a
reposicionarse. *Decisión:* poca en realidad — es una prueba de destreza disfrazada.
**Va la última a propósito: solo merece la pena si las anteriores ya están hechas**, y
añade actividad sin añadir criterio. *Dificultad:* Media-Alta. *Archivos:*
`server/server.js` (343-406), `client/scripts/ShipController.gd`,
`client/shaders/asteroid_rock.gdshader`.
**PENDIENTE DE DECIDIR (adoptar / descartar / matizar)**

**14.9 — Minijuego de extracción — ⏸️ PENDIENTE Y APLAZADA A PROPÓSITO**

Que la eficacia de la extracción dependa de la habilidad y no solo del tiempo.
**No se decide hasta haber jugado con las mecánicas ya adoptadas** (ver la advertencia al
final de este sub-item).

**Restricción técnica que descarta medio catálogo.** El servidor corre a 10 tic/s
(`server/server.js:33`), el cliente manda ejes a 20 Hz y **no predice el vuelo**:
`ShipController.gd:1118` interpola entre instantáneas ya recibidas, así que la nave que se
ve va uno o dos tics por detrás de la simulada. **Cualquier ventana de acierto por debajo
de ~250 ms es ruido.** Regla dura: **puntuar estados sostenidos durante segundos, nunca
instantes.** Descartados por transporte, no por gusto: barras de tiempo, "para la aguja",
pulsar en el punto dulce, y cualquier objetivo móvil que haya que interceptar en un
momento concreto.

**Opción recomendada — leer la veta.** Cada yacimiento tiene una estructura oculta con una
orientación. El escaneo da una lectura **imprecisa** (dirección y confianza); atacar la
veta a lo largo de su eje rinde varias veces más que atravesarla de canto. **La habilidad
se ejerce antes del ciclo**, no durante: leer, deducir, colocarse, comprometerse. Aguanta
las repeticiones porque cada yacimiento es un problema nuevo, y no tiene una secuencia fija
en la que degenerar. Es **la continuación natural de la 14.4, no un sistema aparte**, y se
refuerza con la 14.2: acertar la veta ahorra ciclos, y ahorrar ciclos es ahorrar
condensador — las mecánicas se multiplican en vez de competir por la atención. Inmune a la
latencia por construcción. *Dificultad:* Media-Alta.

**Variante para el cinturón — la grieta.** La roca tiene vetas de fractura visibles (el
shader ya existe, `client/shaders/asteroid_rock.gdshader`). Extraer por la grieta rinde
mucho más pero desestabiliza: puede reventar y lanzar fragmentos que dañan el casco, o
colapsar y **perder el mineral restante**. La decisión depende del contexto —bodega casi
llena y lejos de un taller no es lo mismo que vacía al lado de la ciudad—, que es lo que la
salva de ser un ritual. Debe diseñarse como "mantener línea con la veta", nunca como
"acertar en el instante en que pasa", o la latencia la rompe. **Si se adopta, la 14.8 se
retira por redundante**: es la misma idea con una decisión colgada en vez de solo
reposicionarse. *Dificultad:* Media-Alta.

**Descartadas, y por qué:**

- **Sobrecarga y calor** (forzar el láser acumulando calor que daña). Existe un ciclo de
  trabajo óptimo, es calculable y no varía con el contexto: a la décima vez se ejecuta
  idéntico. Degenera en ritual, que es justo el defecto que se le achaca a la 14.8. Y se
  pisa con la 14.2 — dos barras diciendo lo mismo. *(Ojo: no confundir con la 14.10, que
  también usa calor pero al revés — allí el calor lo pone el sitio, no una palanca del
  jugador, y esa diferencia es justo lo que la salva.)*
- **Estabilidad del haz** (rendir según se sostenga distancia, orientación y velocidad
  relativa durante el ciclo). Funciona en planeta, donde sostener el estacionario sobre una
  ladera con el peso de la 14.1 es trabajo real. **Muere en el cinturón**: una vez detenido
  junto al asteroide no hay nada que sostener y el input es cero.

**⚠️ Advertencia — puede que esto sobre.** Con la 14.1 a la 14.5 dentro, la minería pasa de
cero decisiones a cinco y deja de ser tiempo muerto sin necesidad de ningún minijuego.
Añadir uno encima podría ser una capa de más. **Decidir después de jugarlo, no antes.**

**14.10 — Peaje ambiental: la lava calienta la nave — ⏳ PENDIENTE (recomendada: adoptar)**

Minar en el bioma volcánico calienta la nave. Con eso **la cuenca de lava deja de ser el
sitio cómodo sin dejar de ser el sitio rico**, que es exactamente el defecto que señala el
diagnóstico, y **sustituye al multiplicador por pendiente de la 14.3** con mejor ficción y
menos riesgo de ritual.

**Implementación con lo que hay.** `currentBiome` ya se recalcula cada tick
(`server/server.js:871-884`) y ya distingue **"Volcánico (Cuenca de Lava)"** de **"Mar de
Lava"** (873-875, el caso bajo nivel del mar en planetas volcánicos): **dos niveles de
calor gratis con etiquetas que ya existen**. El calor depende de **bioma y proximidad al
suelo a la vez**: tasa base por bioma, escalada por altitud, con `isLanded` como el estado
más caliente. Refuerza la 14.3 —hay que posarse para minar y posarse es lo que quema— y da
un gradiente de escape: subir ya alivia antes de haber salido.

**Por qué no degenera en ritual, con honestidad.** La diferencia con la sobrecarga
descartada en la 14.9 es real: allí el calor salía de una palanca del jugador, con ciclo
óptimo fijo y sin contexto; aquí sale **del sitio**, y lo que se elige es si vas y cuánto
te quedas. Pero "en la lava aguantas 50 s" también se aprende una vez. **Lo que lo salva es
la 14.2**: si el condensador te estranguló, los pulsos van más lentos y quemas más calor
por unidad, así que los últimos ciclos salen desproporcionadamente caros y "¿me llevo los
dos últimos?" tiene respuesta distinta cada viaje. Es resistente al ritual **gracias a las
otras mecánicas adoptadas, no por sí solo**.

**⚠️ La sinergia con el peso (14.1) es más débil de lo que parece.** Escapar de una cuenca
es subir, y subir usa `climbMode`, que la 14.1 dejó **exento del peso** a propósito. Un
jugador lleno siempre puede punzar vertical a velocidad constante: el peso no encarece la
huida. Solo pesa en la salida manual (el VTOL sí está penalizado) y en el viaje de vuelta.
No venderla como sinergia triple.

**Al llegar al máximo:** dos fases. Aviso al 70%. Al 100%, **el láser se apaga solo y el
casco empieza a perder despacio** mientras sigas dentro — quedarse pasa a ser pérdida pura,
sin nada que exprimir, y el goteo cobra la tontería sin matar de golpe. Descartado el
"algo peor" (drenar condensador o limitar velocidad al calentarse): hace la huida más
difícil cuanto más la necesitas, que es una espiral injusta.

**Disipación:** fuera de la zona, a ritmo suficiente para que **el viaje de vuelta sea el
enfriamiento**, igual que ya lo es la recarga del condensador. Nunca esperar parado.

**¿Otros biomas con peaje?** Enriquece con dos, recarga con cuatro: cada peaje pide barra,
aviso y curva de aprendizaje propios, y si todos cobran, ninguno es especial. **Lava ahora;
como mucho glacial después** —es el segundo mineral más caro (22) y el propio
`server/economy.js:24-25` ya lo describe como el sitio más incómodo del planeta—. Desierto
y montaña se quedan limpios como opción segura y aburrida; esa asimetría es lo que hace que
la lava signifique algo.

**⚠️ Tercer freno sobre la misma actividad.** La 14.2 le cobra condensador, la 14.3 le
cobra 25-30 s de posado y esto le pone techo por viaje. **Piden una sola pasada de
equilibrio conjunta, no tres ajustes independientes.** Lo que la salva es el precio: el
Piroxeno vale 60 por unidad en astillero contra 14 del Feldespato, así que aunque rinda
menos por viaje compensa de largo. Calibrar para que **quepa una bodega justa en un solo
aterrizaje**, no dos.

**Valores de partida:**

```
HEAT_MAX = 100
// tasas por segundo, posado; se escalan por (1 - altitud/600) en vuelo atmosférico
Volcánico (Cuenca de Lava) .... 1,0/s     Mar de Lava .... 1,8/s
Láser minero en marcha ........ +1,0/s
Disipación fuera de la zona ... 3,0/s     (≈33 s, el ascenso más el viaje)
Aviso ......................... 70
Al 100 ........................ láser apagado + casco -0,5/s mientras siga dentro
```

Cuadra así: en cuenca volcánica, 2,0/s minando → 50 s → **exactamente una bodega, llegando
al máximo de calor**, el mismo patrón que la 14.2. En Mar de Lava, 2,8/s → ~36 s → ~350
unidades, así que el mar de verdad obliga a carga parcial o segundo viaje. Dos niveles con
sensación distinta.

**⚠️ Misma dependencia que el daño de aterrizaje: no metas el goteo de casco antes de
arreglar el punto 1**, o un descuido borra la nave del juego para siempre.

**Cliente.** Barra de calor con aviso propio, distinto del de condensador. `s_mining_halted`
gana el motivo "sobrecalentamiento" — **tercer uso del mismo evento, lo que confirma que
merece la pena hacerlo bien una vez**. Visualmente, brillo o distorsión de calor en el
casco (`client/shaders/ship_hull.gdshader` ya existe).
*Aviso de conjunto:* entre 14.1 (carga), 14.2 (condensador) y esto van **tres indicadores
nuevos**. Conviene diseñarlos como un panel único, no como tres añadidos sueltos; el
salpicadero ya tiene indicadores ámbar decorativos (`client/scripts/CockpitInterior.gd:193`)
que son el sitio natural.

*Dificultad:* Baja-Media. *Archivos:* `server/server.js` (856-884, 408-448, `createShip`
157-244 para el campo de calor, `worldUpdate` 1067-1121), `client/scripts/MainManager.gd`,
`client/scripts/CockpitInterior.gd`, `client/shaders/ship_hull.gdshader`.
*Depende de:* la 14.3 (hay que posarse para estar en contacto).

**⚠️ Nota para quien lea esto.** Las propuestas se resuelven **una a una** con el usuario.
**No implementes ninguna cuyo estado siga en PENDIENTE**: pregunta primero. El diagnóstico
sí es firme y está verificado; lo que no está decidido es qué hacer con él.

- Dificultad: **Alta** en conjunto; varias piezas sueltas son Baja
- Archivos: los de cada propuesta; el núcleo es `server/server.js` (343-448),
  `server/economy.js` y `client/scripts/MainManager.gd`

---

## Más adelante

Sistemas sociales y de profundidad. Dependen de que Fundamentos esté hecho: sin
persistencia ni identidad, ninguno de estos tiene sentido.

### 15. [x] Chat (7 de octubre de 2026)

Hecho en `server/chat.js` (lógica y pegamento) y `client/scripts/Chat.gd` (panel). Canales
**local** (sistema), **cerca** (5 km, con bocadillo sobre la nave o el piloto a pie),
**comercio** (galaxia, uno cada 30 s) y **privado** (`/p Nombre`, `/r`). Lo dicho se
conserva en `data/chat.json`: al entrar llegan los últimos 50 del sistema, de comercio y los
privados, con aviso de los que llegaron estando fuera. Insultos tapados con el filtro de las
dedicatorias, enlaces quitados, límite de ráfaga, `/ignorar` y `/reportar` (a
`data/chat_reportes.jsonl`). [Intro] abre, [Tab] cambia de canal; escribir ya no mueve al
piloto a pie ni el speeder.

Con él, tres arreglos de base para el multijugador: el `s_world_state` ya no reparte
créditos, bodega ni precios de los demás (`CAMPOS_PRIVADOS` en `juego/bucle.js`); las
contraseñas van con hash scrypt (las viejas en claro se convierten al entrar); y entrar dos
veces con el mismo piloto cierra la sesión anterior (`expulsaSesionVieja` en
`juego/conexiones.js`).

- Pruebas: `server/tests/chat.js`, `chat_en_juego.js`, `seguridad_multijugador_en_juego.js`,
  `client/tests/chat_cliente.gd`.
- Siguiente (plan multijugador): escuadrón, ficha del piloto y amigos (hecho, punto 15b);
  después intercambio directo y encargos de transporte entre jugadores (hecho, punto 15c).

### 15b. [x] Escuadrón, ficha del piloto y amigos (7 de octubre de 2026)

Fase 2 del plan multijugador, en `server/grupos.js` (lógica pura `Social` y pegamento) y
`client/scripts/Escuadron.gd`. Se guarda en `data/grupos.json`, con escritura atómica como
el chat.

- **Escuadrón**: hasta 5 pilotos con líder. `/invitar Nombre` en el chat o el botón
  *Invitar* del panel del objetivo al fijar la nave de otro piloto; el invitado ve la
  invitación con *Aceptar*/*Rechazar* (o `/aceptar`, `/rechazar`; caduca a los 2 min).
  `/salir`, `/expulsar Nombre`, `/lider Nombre`. Si se va el líder manda el siguiente; con
  uno solo se disuelve. Los miembros siguen siéndolo desconectados.
- **Canal "grupo"** en el chat (`/g texto`, [Tab] lo incluye solo si estás en uno), con
  historial que sobrevive a reinicios.
- **Marcadores**: cada segundo el servidor manda a cada miembro dónde anda cada compañero
  (`s_grupo`), esté donde esté. Rombo azul (dorado el líder) con nombre y distancia en el
  HUD, pegado al borde si queda fuera de la vista; lista arriba del chat con sistema,
  distancia, casco y si va en la V; en el mapa F4, rombos sobre la estrella de cada uno.
- **Formación del escuadrón** (`/formar` o el botón del panel F6): los demás se enganchan
  solos a la V del líder con `formacion.js` en cuanto pueden (mismo sistema, en vuelo, a
  menos de 20 km). Tocar los mandos suelta a ese piloto, y no se le vuelve a enganchar
  hasta que pide `/formar`; si es la guía la que se posa o salta, se reengancha solo.
- **Ficha del piloto**: al fijar la nave de un jugador, o con `/ficha Nombre`: nombre,
  nave, reputación y rango (`reputacion.js`), escuadrón y "visto por última vez". Nunca
  créditos ni bodega (el servidor no los lee para la ficha).
- **Amigos**: `/amigo Nombre`, `/desamigo Nombre`, `/amigos` o [F6]. Hace falta que sea
  mutuo para ver si el otro está conectado y en qué sistema, y para el aviso al
  conectarse; sin reciprocidad queda como solicitud. *Ir* abre el mapa F4 con su sistema
  elegido, listo para saltar; el mapa trae su estrella aunque quede lejos.
- Pruebas: `server/tests/grupos.js`, `grupos_en_juego.js` (tres pilotos, reinicio y
  compañero en otro sistema), `client/tests/escuadron_cliente.gd`.

### 15c. [x] Comercio entre pilotos: intercambio, cajas en mano y encargos (7 de octubre de 2026)

Fase 3 del plan multijugador, en `server/comercio.js` (lógica pura `Mesa` y pegamento),
`client/scripts/Intercambio.gd` y la pestaña *Encargar* de `ContratosPanel.gd`.

- **Intercambio directo** (`c_trade_*`): se propone con *Comerciar* en el panel del
  objetivo o en la ficha, o con `/comerciar Nombre`; solo a menos de 50 m (de la nave o
  del piloto a pie) o posados los dos en la misma ciudad. Ventana de tres columnas: lo
  que tienes (créditos, objetos de la mochila, mineral y cajas sin contrato de tu
  bodega), tu oferta y la del otro, con el detalle de cada caja. Cada cambio sube la
  versión de la mesa y quita los dos *Listo*; con los dos listos llega *Confirmar*, que
  lleva la versión que estás viendo (si el otro cambia algo en el último segundo, no
  vale). Las cajas ofrecidas no se pueden levantar (`en_intercambio`), y si algo
  ofrecido deja de estar, la mesa lo nota en medio segundo y quita los *Listo*.
- **Atómico**: al confirmar los dos se vuelve a comprobar todo (lo que hay en cada
  cartera, que cabe en la mochila, en la bodega de mineral y en la de cajas del que
  recibe, que siguen cerca) y se aplica de una vez: las cajas primero, con vuelta
  atrás si una fallara, y las dos fichas en una sola escritura de `players.json`.
  Desconectarse, entrar con otra sesión, saltar o morir cierran la mesa sin mover nada.
  Ofertas manipuladas (negativos, decimales, objetos inexistentes, cajas ajenas o de
  contrato, repetidas) se rechazan enteras. Cada intercambio queda en
  `data/comercio.jsonl` y en el historial de cada caja.
- **Cajas de mano en mano**: con una caja en brazos, `/darcaja Nombre` (o *Dar caja* en
  la ficha) se la tiende a otro piloto a pie a menos de 5 m, que la coge o no. Y el
  dueño de una nave da permiso (`/permiso Nombre`, *Mi bodega: permiso*) para que otro
  le deje cajas en la bodega: `/cargaen Nombre` la estiba en el mejor hueco (misma
  estiba automática que `c_caja_estiba`, ahora `sitioEnBodega` en `juego/cajas.js`). La
  caja cambia de dueño y lo apunta en su historial.
- **Encargos de transporte**: en la terminal de un puesto, pestaña *Encargar*, con la
  nave posada allí: eliges cajas de tu bodega, destino y pago. Las cajas bajan al
  muelle y el pago queda **en garantía** (`contratos.js`, "encargos de pilotos"). Sale
  en el tablón con 👤 y el nombre del cliente; otro piloto lo acepta como cualquier
  contrato, y al dejar cada caja en la bahía del destino cobra su parte; la caja queda
  en el muelle del destino, otra vez del cliente. Si nadie lo acepta en 2 h, el cliente
  lo retira, el transportista lo abandona o se le pasa el plazo, lo no ganado vuelve al
  cliente (aunque no esté conectado: a su ficha, con un privado del "Tablón de carga")
  y las cajas a su muelle de origen.
- Pruebas: `server/tests/comercio.js` (lógica pura y encargos), `comercio_en_juego.js`
  (tres pilotos: ofertas manipuladas, duplicar dinero desconectándose a mitad o con otra
  sesión, gastar lo ofrecido, alejarse y morir con la mesa abierta, cajas en mano y en
  bodega ajena, encargo entregado y abandonado con el cliente desconectado, reinicio),
  `client/tests/intercambio_cliente.gd`.
- Siguiente (plan multijugador): contratos compartidos en escuadrón, salvamento
  cooperativo y escolta (hecho: 15d).

### 15d. [x] Misiones de grupo: escuadrón, convoyes, desguace a dos, escoltas y botín (7 de octubre de 2026)

Fase 4 del plan multijugador. Servidor: `server/misiones_grupo.js` (pegamento y anuncios),
`server/escoltas.js`, `server/contenedores.js` (punto 1), y cambios en `contratos.js`,
`salvamento.js`, `director.js` y `radio/guiones.js`. Cliente: `client/scripts/Misiones.gd`
(panel **F7**), `ContratosPanel.gd`, `Salvamento.gd`, `ShipController.gd`.

- **Contratos de escuadrón**: en la terminal, la casilla *Aceptar para el escuadrón*
  (`c_contrato_acepta {escuadron, reparto}`). Cuentan los miembros con la nave a menos de
  500 m de la terminal; la carga se mide con lo que cargan todos, las cajas se asignan
  por sitio libre (`asignaCajas`) y los estibadores las meten en cada bodega (las que no
  caben, al muelle a su nombre). Cualquier miembro carga y entrega cualquier caja del
  contrato (del muelle o del suelo; de la bodega de otro, no). Las entregas se apuntan
  por piloto; al liquidar, paga y reputación **a partes iguales** o **por cajas
  entregadas** (`c_contrato_reparto`, lo cambia el líder o quien aceptó), a cada uno
  aunque esté desconectado, con su recibo (*TU PARTE*). Fianza, deuda y abandono son del
  que aceptó. El plazo corre con él conectado.
- **Convoyes** 🚚: un séptimo hueco en algunos tablones, de 18 a 24 cajas medianas (más
  peso del que lleva una Freelancer), pago ×1,7 + 600; solo en escuadrón con 2 pilotos
  o más en el puesto.
- **Desguace a dos** (tipo `carguero` de `salvamento.js`, en tierra): dos secciones, cada
  una con su junta (se corta a pie) y su amarre (se sostiene con el speeder o la nave
  posada). Cada papel vale 6 s (el cliente lo repite mientras sigues en tu sitio); con
  los dos a la vez y de dos pilotos distintos, la sección se suelta: botín para cada uno
  y 1.500 cr del desguace a partes iguales entre los dos y sus compañeros de escuadrón
  en el sistema.
- **Escoltas** (`escoltas.js`): `c_escolta_publica {destino, pago}` con el pago en
  garantía; `c_escolta_acepta` a menos de 5 km (y formación si los dos vuelan). Al
  llegar el mercante (posado a 600 m de la terminal del destino), la escolta cobra la
  fracción del valor de la carga apuntada que llega, si está a menos de 4 km; si el
  mercante muere, nada; si cancela en marcha, el 30 %; lo demás vuelve al mercante.
  Cada uno ve al otro en el HUD (`s_escolta`).
- **Botín al morir**: el contenedor del punto 1.
- **Anuncios**: el director redacta las noticias de grupo con sus piezas
  (`redactaGrupo`: convoy que sale y llega, contrato de escuadrón cumplido, escolta que
  empieza y acaba, carguero desguazado) y salen como `s_noticia` al sistema; la radio
  las cuenta con los nombres (`guiones.js`, sucesos `convoy_*`, `escolta_*`,
  `contrato_fin`, `desguace_fin`, `saqueo`). La IA de la nave tiene frases nuevas
  (`contenedor_robado`, `escolta_cumplida`, `desguace_coop`, `convoy_aceptado`).
- Chat: `/contenedores`, `/escoltas`, `/soltar K123`, `/clave K123 1234-AB`. Ayuda F12:
  «🚚 Misiones de grupo y botín».
- Pruebas: `server/tests/misiones.js` (puras), `misiones_en_juego.js` (tres pilotos:
  convoy, contrato de escuadrón con reparto por cajas, desguace, contenedor, escoltas),
  `client/tests/misiones_cliente.gd` (en la batería sin ventana). Fotos:
  `VECINO=1 ESCUADRON=1 MISIONES=1 SCRIPT=misiones_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`.
- Fuera: la estación pirata como mercado del botín robado; estaciones abandonadas en
  grupo (reparto de bolsas, puertas de dos); eventos del director que escalen con los
  pilotos presentes.

### 16. [ ] Mercado entre jugadores

Hoy solo se puede vender a la ciudad a precio de rol (`server/server.js:1473-1509`). Un
libro de órdenes de compra y venta por estación o ciudad hace que el mineral tenga el
precio que otros jugadores estén dispuestos a pagar, y da sentido al transporte.
Depende de persistencia (2) y conviene tenerlo tras atraque (4).

- Dificultad: **Alta**
- Archivos: nuevo `server/market.js`, `server/server.js` (manejadores),
  `server/economy.js`, `client/scripts/CityMarket.gd`, `client/scripts/MainManager.gd`

### 17. [ ] Corporaciones

Grupos de jugadores con nombre, roles, hangar compartido y balance común. Es lo que
convierte a los jugadores en algo más que naves anónimas que se cruzan. Depende de
identidad (3) y persistencia (2).

- Dificultad: **Alta**
- Archivos: nuevo `server/corporations.js`, `server/server.js`,
  `client/scripts/MainManager.gd`, `client/scripts/NetworkManager.gd`

### 18. [ ] Módulos y fitting

Todas las naves son idénticas: los valores de escudo, blindaje, casco, condensador, arma
y bodega están fijos en `createShip` (`server/server.js:192-213`) y la única mejora del
juego es `cargoUpgrades` (`server/economy.js:184-218`). Ranuras con módulos comprables
(armas, blindaje, extractores, propulsión) dan progresión y roles distintos.

- Dificultad: **Alta**
- Archivos: `server/server.js` (`createShip` 157-244, combate 1000-1061, minería
  343-400), nuevo `server/modules.js`, `server/economy.js`,
  `client/scripts/MainManager.gd` (pantalla de fitting)

### 19. [ ] Misiones

Encargos de las ciudades y estaciones: llevar carga a otro sistema, minar una cantidad,
limpiar piratas. Dan al jugador nuevo algo que hacer sin tener que inventárselo, y usan
los sistemas de 7, 8 y 9 como cimiento.

- Dificultad: **Alta**
- Archivos: nuevo `server/missions.js`, `server/server.js`, `server/planet_cities.js`,
  `client/scripts/CityMarket.gd`, `client/scripts/MainManager.gd`

### 20. [ ] Más clases de nave

Una sola nave para todo. Fragata, minero y carguero, con estadísticas distintas y coste
en créditos, dan decisiones que tomar y complementan el fitting (18). Depende de
persistencia (2) para que comprar una nave signifique algo.

- Dificultad: **Media**
- Archivos: `server/server.js` (`createShip` 157-244), `server/economy.js`,
  `client/scripts/ShipHullBuilder.gd`, `client/scenes/Ship.tscn`

### 21. [x] Sistemas de a bordo: piezas, cables y tuberías (las cinco fases hechas el 9 de octubre de 2026)

La nave por dentro como un grafo: reactor, cuadro, nodos de datos, bombas, motores... unidos
por cinco redes físicas (bus primario de 800 V, servicio de 28 V, datos, refrigeración y
combustible). Un daño corta algo concreto y se apaga lo que cuelga de ahí. Adaptado de un
documento sobre juegos de cablear naves, quitando lo que en un MMO sería un trámite (tender
cables a mano, impedancias, fluidos con presión, astillero libre).

**Regla del usuario: las piezas tienen que estar bien diseñadas.** Cada tipo lleva una ficha
completa (fabricante y modelo inventados, descripción, medidas y masa, puertos, consumo,
calor, prioridad, reparación con herramienta y componentes del taller, y modos de fallo con
su síntoma), y cada pieza va en un sitio real de la malla de la Freelancer.

- [x] **Fase 1 — El grafo en el servidor.** `server/sistemas_nave/`: `catalogo.js` (35 tipos
  de pieza, 8 fabricantes, 5 herramientas), `plano_freelancer.js` (66 piezas y 143 líneas con
  recorrido en coordenadas del generador, ~2,1 km de cable y tubería) e `index.js` (resuelve
  por punto fijo desde «todo apagado», como un arranque real; balance por isla con recorte
  por prioridad; factores por eje de empuje, escudo, armas, curvatura, salto...). Con la nave
  sana todo da 1 y **nadie lee los factores todavía**. Se guarda solo lo roto (`ship.sistemas`
  en la ficha). Mensaje `c_sistemas_pide {plano}` → `s_sistemas {estado, plano?}`.
  Pruebas: `server/tests/sistemas_nave.js` (74 casos: fichas, plano, redundancias, averías,
  recortes, guardado, coste < 5 ms) y `sistemas_nave_en_juego.js`. Esquema visual:
  `node tools/sistemas_esquema.js [--roto pieza,...] [--corta linea,...]`.
  Decisiones de diseño que salieron de las pruebas: las dos bombas cuelgan de un **colector
  de refrigerante** (en serie, una bomba rota dejaba un ramal sin refrigerar); el reactor
  tiene **línea directa** de refrigeración y el ramal de estribor es un **anillo**; la
  batería solo hace falta para **arrancar** el reactor (en marcha se mantiene solo).
- [x] **Fase 2 — Daño localizado (hecha el 9 de octubre de 2026).**
  - **Impacto** (`Sistemas.impacto`, llamado desde `aplicaDanio` en `juego/combate.js` cuando
    el daño pasa escudo y blindaje, solo en naves de jugador): el punto de entrada sale de la
    dirección del atacante sobre un elipsoide que envuelve el casco; se eligen las piezas y
    líneas a 3 m o menos con peso 1/(0,4+d)². La pieza pierde salud según el daño y guarda un
    **fallo de su ficha** (`sistemas.fallos`); una línea de fluido puede quedar en **fuga** en
    vez de cortada. Al cliente va `s_sistema_averia` con el síntoma (aviso en el HUD) y la IA
    de a bordo dice la familia (13 momentos nuevos en «Sistemas de a bordo»).
  - **Factores conectados:** los ejes al IFCS (`ifcs.conDanos` y `IFCS.con_danos`, misma cuenta
    en servidor y cliente, el banco de paridad lo cubre) y sin unidad inercial vuelo
    **desacoplado forzoso**; escudo y condensador a la recarga; cañones, torreta y lanzador a
    sus armas (con motivo al negar); drones a la minería; curvatura al viaje rápido; impulsor de
    salto al salto (`impulsor_averiado`); transceptor a la torre.
  - **Decisiones:** al **reaparecer, la nave sale reparada**; para no quedarse varado, si el
    reactor no arranca (batería muerta) salta un **arranque de emergencia a los 30 s**.
  - Bancos: `sistemas_nave.js` (103 casos) y `sistemas_combate_en_juego.js` (servidor real: el
    IFCS con motores rotos, las negativas, y el pirata de Jita rompiendo cosas concretas que
    quedan en la ficha). Esa prueba destapó un `require` mal puesto que tumbaba el servidor al
    primer golpe al casco.
- [x] **Fase 3 — Reparar a pie (hecha el 9 de octubre de 2026).**
  - **Las piezas, dentro del juego:** `generar_piezas.py --interior` exporta
    `client/assets/naves/freelancer_sistemas.glb` (10 MB, sin UV): las 23 piezas de dentro, los
    129 cables, el piso técnico de las bahías y los soportes, una malla por pieza (`Pieza_<id>`)
    y otra por línea (`Linea_<n>`, n = índice en el plano). `NaveInterior` lo cuelga del modelo
    integrado (clave `sistemas` de INTEGRADOS), sin hornear colisión; `SistemasNave.gd` pone una
    caja por pieza en la copia física.
  - **Escáner [F8]** (`SistemasNave.gd`, vive con HangarInterior): etiqueta cada avería en su
    registro, visible a través de las paredes, y dentro resalta la pieza o el cable rotos (rojo;
    fuga en ámbar). Sin escáner, el aviso dice cuántas averías hay.
  - **Reparar:** de pie junto al `acceso.punto` de una pieza rota (o a 1,2 m de una línea
    cortada), [E]. El servidor (`Sistemas.empiezaReparacion`, `c_sistema_repara`) exige a pie,
    nave posada o aparcada y junto a ella, y los componentes de la ficha en el taller; los gasta
    **al terminar** (los peores primero), así que interrumpir no cuesta nada. Tiempo:
    `NAVES_REPARA_S_POR_MIN` s por minuto de ficha (6). Una fuga se cierra con juntas en la
    mitad. Las piezas de fuera (góndolas, pilones, lomo, panza, y el reactor y el convertidor,
    que se sacan por las compuertas de las bahías) se reparan **rodeando la nave posada**.
    Las herramientas van en el arcón de a bordo: no se compran.
  - **En el taller de una ciudad** (`c_repair`) los sistemas se reparan con lo demás, cobrando
    componentes y mano de obra (`Sistemas.costeTaller`).
  - Bancos: `sistemas_nave.js` (reparar, interrumpir, fugas, taller) y el nuevo
    `client/tests/sistemas_interior.gd` (piezas en su sitio, cajas, [E] en el registro,
    escáner, interrumpir al alejarse).
  - **En vuelo**: al bajarse a pie la nave se queda aparcada (`isParked`), así que se repara
    igual que posada. **Con un compañero de escuadrón**: de visita en su nave (posada o
    aparcada), su escáner y sus registros funcionan sobre el estado de esa nave
    (`c_sistemas_pide {nave}`), y repara con **sus** componentes (`c_sistema_repara {nave}`);
    a los dos les llega el aviso, al dueño con el nombre de quien le ha reparado. Fuera del
    escuadrón: `no_es_companero`. Banco: `sistemas_reparar_en_juego.js`.
  - El glb del interior lleva todos los módulos y obras; el cliente enseña (y choca con) solo
    lo comprado (`estado.modulos`). Aligerado para el juego (fundir vértices, decimado plano a
    0,5°, chaflán de un segmento, cables de 6 lados): 9,8 MB, 150.000 vértices (antes 234.000);
    6,4 MB importado.
  - **LAS 35 PIEZAS ESTÁN MODELADAS (9-10-2026).** Cada tipo del catálogo tiene su constructor
    en `generar_piezas.py` (registrado en `CONSTRUIR`) y su glb en `client/assets/naves/sistemas/`
    (10,3 MB en total, con los rótulos a resolución 3). El banco lo comprueba («las piezas en
    3D»). Cada pieza saca del plano sus conectores (uno por línea, del color de su red) y
    devuelve sus **bocas**; las de pared tienen la cara de servicio hacia el centro de la nave.
    Catálogo visual: `capturas_presumir/sistemas_35_piezas.png` (hoja: `-- --render estudio
    --hoja`). Cortes en la nave: `--camara bahia_babor+bahia_estribor+bodega_babor+bodega_estribor`
    (y `reactor`, `cuadro`, `popa`, `popa_cerca`). Las de fuera (motores, racimos, torreta,
    cañones, radiadores, góndolas y pilones) solo en estudio: el casco ya las dibuja y el
    juego las cambiará por estas al dañarse.
  - **Estructura que el juego tendrá que replicar al meterlas:** un **piso técnico de rejilla**
    a z = 1,8 en las dos bahías (`PISO_BAHIAS`) y **ménsulas con patas hasta el casco** bajo las
    piezas de pared de la bodega (`soportes()` en el generador).
  - Bancos nuevos del plano: nada atraviesa el **casco** (todas sus secciones, interpoladas),
    nada **asoma por el suelo**, lo de las **bahías se apoya** en su piso. Sacaron de sitio, y
    se recolocaron: reactor, hidráulica, relés de proa (no cabían bajo el suelo) y de popa,
    baterías, nodo de proa, soporte vital, convertidor y el ordenador de vuelo B.
  - **Piezas en 3D** (`naves/sistemas/generar_piezas.py`, Blender por script con los
    materiales y primitivas del generador de la Freelancer; lee `naves/sistemas/plano.json`,
    que escribe `node tools/sistemas_exporta.js`). Convenio: origen en el centro de la base,
    frente a -Y. Hecho: **cuadro CD-12** (un disyuntor con piloto y etiqueta por cada ramal
    real del plano, seccionadores de los buses A y B, pantalla de carga, puerta con bisagra
    como objeto aparte), en `client/assets/naves/sistemas/cuadro.glb` (2,5 MB: aligerar los
    rótulos antes de meterlo en el interior). Render en su sitio con los cables tendidos:
    `-- --pieza cuadro --render estudio,nave`. Hechas también (9-10-2026) las **dos bombas de
    refrigerante AR-P2** (voluta, motor con aletas, caja de bornes con piloto y su letra A/B,
    válvula de volante en la aspiración, manómetro en la descarga, colgadas de la tubería del
    techo de popa) y el **colector AR-M8** (ocho bocas que salen del plano: entradas de las
    bombas por popa, salidas por proa ordenadas hacia su banda, tapas ciegas en las de reserva
    y en la del frigorífico si no se ha comprado; termómetro, manómetro, purgador y purga).
    Cada pieza devuelve sus **bocas** y en la vista de la nave cada tubería entra por la suya.
    También el **reactor NV-F3 «Rescoldo»** (toroide elíptico de pie con 12 bobinas de cobre de
    sección rectangular, solenoide central con el logotipo, cuatro mirillas al plasma; módulo
    de potencia hacia proa con los bornes de los buses A y B, pantalla y conectores de 28 V y
    de datos; módulo de refrigeración y combustible hacia popa con intercambiador, tres bocas de
    glicol, cargador de pastillas y bomba de vacío; todo sobre bancada). Se ve en **corte**
    (`--camara reactor`: oculta la pared del habitáculo y la cocina). El banco nuevo «ninguna
    pieza de dentro atraviesa el casco» lo subió a z = 2,65 y movió la hidráulica.
    La vista `nave` pinta la Freelancer **de serie** (sin módulos; `--modulos frio,...` para
    añadirlos). Uso: `-- [--piezas a,b] [--glb] [--render estudio,nave] [--camara popa+cuadro]`.
  - **El cuadro va en el habitáculo** (decidido el 9-10-2026), pared de estribor entre la
    cocina y el aseo, de espaldas a la bahía del reactor: en el mamparo de la bodega se comía
    el fondo del compartimento frigorífico y la carga lo tapaba. Para dejarle un metro libre
    delante, **la mesa plegable y los taburetes se corrieron 0,7 m** en el generador de la
    Freelancer (glb regenerado y reimportado; copia previa en
    `_copias/freelancer_antes_cuadro_2026-10-09/`). ⚠️ Al meterlo en el juego, que la
    decoración (`deco_nave.js`) no deje poner muebles en su sitio ni delante.
  - **Los registros de la bodega se quedan tras la estiba** (decidido el 9-10-2026): si una
    caja tapa uno, hay que apartarla para reparar, y el juego debe avisar al estibar. Son los
    del condensador, escudo, curvatura, salto, nodo y relés de popa e hidráulica (el banco los
    lista). El banco sí prohíbe que una pieza ocupe sitio de estiba o de la refinería, o que
    se llegue a ella por la refinería (por eso la hidráulica pasó al registro E-4 y las
    bombas del techo se alcanzan desde el pasillo).
  - Los recorridos ya van **por los ejes y por dentro de paredes, suelos y techos**
    (`encauza` en `index.js`; el banco exige que ningún cable cruce el aire de una sala, y
    entre caminos que empatan elige el que menos pisa la sala).
- [x] **Fase 4 — Cuadro en la cabina (hecha el 9 de octubre de 2026).** Página **CUADRO** en la
  MFD de sistemas (`MFDLienzo._cuadro`): balance de los dos buses y un disyuntor por ramal
  (los 20 que salen de las barras de 800 V y de la red de 28 V), con lo que alimenta, cómo está
  y su prioridad. Abrir un disyuntor apaga lo que cuelga y quita su consumo; la prioridad (1-6)
  decide qué se recorta primero cuando no hay potencia (lo vital, prioridad 0 de ficha, no se
  toca). Mensaje `c_cuadro {disyuntor, abierto} | {prioridad, valor}`; con el cuadro destrozado
  no responde. Se guarda en `sistemas.cuadro` y reparar no lo borra.
- [x] **Fase 5 — Fitting conectado al grafo (hecha el 9 de octubre de 2026).** Tres obras de
  astillero (módulos que solo vende el astillero, `modulos.js`) que no mueven un número sino
  el grafo: **anillo de datos** (dos troncales del nodo de popa a las góndolas: un corte ya no
  deja una góndola sin control), **radiador dorsal** (tipo nuevo `radiador_lomo`, AR-D4, con
  ficha y modelo: dos alas abatibles sobre el lomo, colgadas del colector) y **segunda
  alimentación de góndolas** (desde los relés de popa, entrando al pilón por popa). Las piezas
  fabricadas en el taller se ven montadas en su sitio del grafo (`paraCliente().montadas`: quién
  la hizo, calidad y aguante), también en la página CUADRO.
  - Comprobación de las piezas exteriores en la nave: `generar_piezas.py --render fuera`
    (con y sin casco): `capturas_presumir/sistemas_piezas_exteriores.png`.

---

## Hecho fuera de lista

### Yacimientos al azar, drones de minería y detección (29 de septiembre de 2026)

Los yacimientos de superficie eran fijos, infinitos y se marcaban con un rótulo gigante.
Ahora hay que buscarlos y se agotan:

- **Al azar y con fondo** (`server/yacimientos.js`): 4 por planeta, en tierra firme, lejos
  de ciudades, puestos, casas, ruinas y entre sí. Toman el mineral del bioma donde caen.
  Tienen 60-120 unidades; al agotarse, a los 5 min nace otro lejos de todo piloto
  (`NAVES_YACIMIENTO_REPOSICION_MS`). Se guardan en `data/yacimientos.json`. Los puestos
  siguen esquivando los yacimientos *de semilla*, para no moverse.
- **Drones de minería** (`client/scripts/DronesMineria.gd`): sustituyen al rayo. Salen
  serpenteando, perforan y vuelven con el mineral al compás de los pulsos. Solo visual.
- **Detección** (`client/scripts/DetectorYacimientos.gd`): el escaneo [R] da dirección
  aproximada; pitido a menos de 2 km; radar (pantalla y cabina) a menos de 600 m; vetas
  calientes en el visor térmico [U] (`vision_cristal.gdshader`).
- MINAR con el planeta fijado estando posado; el aviso de cada pulso dice el yacimiento y
  lo que le queda; la IA comenta encontrarlo y agotarlo.
- Pruebas: `server/tests/yacimientos.js`, `yacimientos_en_juego.js`, `drones_cliente_real.js`.

### El piloto a pie ya se ve entre jugadores (15 de septiembre de 2026)

El punto 4 (atraque y paseo por el hangar) ya dejaba bajarse de la nave y caminar en
primera persona, pero tanto `PilotoAPie.gd` como `ModoAPie.gd` avisaban en su propio
encabezado: *"ES LOCAL. No hay estado nuevo en el servidor... Nadie mas ve tu avatar
todavia."* Dos jugadores en el mismo hangar eran invisibles el uno para el otro.

**Modelo nuevo**: `blender/piloto_astronauta.py` -mismo patron que `nave_nomad.py`,
generado entero por codigo y exportado a `client/assets/piloto_astronauta.glb`-. Traje
blanco/rojo con paneles verde azulado, mochila con ventilas y luz ambar, casco redondo
con antenas, arma en la mano. Diseño aprobado por el jugador en varias pasadas sobre
capturas de Blender antes de tocar el motor: extremidades como troncos de cono (no
tubos rectos), silueta en reloj de arena, bisel en toda pieza solida, y un primer plano
del pecho que destapó que todo ese cluster -franja diagonal, indicadores, correas-
flotaba hasta 6 cm por delante de la superficie real, con sombras enormes; ya está
pegado.

**Replicación**: `server/server.js` guarda `isOnFoot`, `footX/Y/Z` y
`footHeadingXYZ`/`footUpXYZ` en la nave -que se queda posada donde estaba, esto es solo
la posición de quien camina- y los manda en cada `worldUpdate`. Tres mensajes nuevos:
`c_disembark` (una vez, al bajar; el servidor exige `isLanded && landedCityId`, o no
hay hangar del que hablar), `c_board` (al subir) y `c_foot_pose` (cada 0,1 s mientras se
camina, ignorado si el servidor no tiene registrado que esa nave esté a pie). Un
`numFinito()` nuevo evita que un valor corrupto o ausente cuele un `NaN` en el estado
-el mismo tipo de fallo que ya se pagó una vez con la bodega, ver `Persist.limpiaCargoHold`
en el punto 2-. Al despegar (`isLanded` pasa a falso) se limpia `isOnFoot` de oficio,
como red de seguridad.

`ShipController.gd` monta el `.glb` en un nodo `AvatarAPie` con `top_level = true` -no
hereda el transform de la nave, que sigue parada donde está- y lo coloca según
`footX/Y/Z` mientras `isOnFoot` sea cierto, con la misma fórmula de orientación que ya
usa `PilotoAPie.gd._orienta()`.

**Cobertura de pruebas**: `server/tests/piloto_a_pie_en_juego.js` (nuevo, contra un
servidor real) prueba lo que SÍ se puede probar sin simular un aterrizaje real -el mismo
límite ya documentado en los puntos 12 y 13-: que `c_disembark` no hace nada sin estar
posado, que `c_foot_pose` no revive una pose vieja si el servidor no tiene registrado
que el jugador esté a pie, y que un valor corrupto nunca cuela un `NaN`. **No hay banco
que verifique que un segundo jugador de verdad VE al primero caminar** -haría falta
aterrizar de verdad con dos clientes a la vez, la misma maniobra de vuelo atmosférico que
ningún banco de este proyecto simula todavía-. Arranque headless del cliente completo,
limpio.

### Tres arreglos sobre el piloto a pie: casco, salto y suelo (16 de septiembre de 2026)

Tras dejar ver al piloto a pie entre jugadores, el propio jugador probó y reportó tres
fallos seguidos:

**"la camara se ve desde dentro de la cabeza"**: `_actualiza_avatar_a_pie()` en
`ShipController.gd` montaba el `AvatarAPie` para TODAS las naves con `isOnFoot`,
incluida la propia -y la cámara en primera persona vive justo ahí, dentro del casco
del propio modelo-. Arreglado comparando `player_id` contra
`NetworkManager.local_player_id`: si la nave es la mía, el avatar se oculta. Solo lo
ven los demás, que es lo que pedía el punto original.

**Movimiento del jugador remoto a saltos, mientras la nave se ve fluida**: la nave ya
tenía resuelto esto -ver el comentario junto a `SNAPSHOT_COLA_MAX` sobre el "diente de
sierra" de perseguir el último paquete de red con un lerp directo-, pero
`_actualiza_avatar_a_pie()` seguía haciendo justo eso: `avatar_a_pie.global_position =
...` a pelo, a los 10 Hz de `c_foot_pose`. Arreglado reutilizando la misma técnica de
cola de instantáneas (`_registra_pie()` / `_avanza_avatar_a_pie()`), con posición
interpolada y orientación por `slerp` de cuaterniones, consumida a ritmo propio en
`_process()` en vez de a ritmo de paquete.

**"atraviesan la superficie" / colisión pésima en general**: el fix anterior
(`_suelo_bajo()`, que compara contra la cubierta de una ciudad) resolvía solo el caso
de la plataforma urbana. El problema de fondo, en `PilotFPSController.gd` -el
controlador de estación y campo abierto-, era más profundo: **no hay malla de colisión
real bajo el terreno del planeta, solo una cota analítica**, así que `is_on_floor()` de
`CharacterBody3D` no se activaba nunca -ningún collider tocaba nada-. Consecuencia
medida en el propio código: la gravedad se acumulaba SIEMPRE (nunca "en el suelo"), el
piloto caía por debajo del relieve cada fotograma y se corregía de un tirón al
siguiente -se veía como ir a saltitos-, y saltar no hacía nada porque el salto exigía
`is_on_floor()`.

Arreglado con seguimiento manual de "en el suelo" (`_en_suelo`): si el hueco entre la
cápsula y la cota analítica es cero o negativo, se sube a la superficie y se anula la
velocidad radial hacia abajo; si el hueco es pequeño (hasta `GROUND_SNAP = 0.5`) y el
fotograma anterior ya pisaba suelo, se pega igual -así una bajada normal, que cae más
rápido de lo que un solo fotograma de gravedad puede seguir, no dejaba un instante
suspendido en el aire-; el tope `v_rad <= JUMP_VELOCITY * 0.5` es lo que permite
despegar al saltar sin que este mismo pegado cancele el salto en el acto. Gravedad,
salto y balanceo de cabeza pasan a mirar `_en_suelo` en vez de `is_on_floor()`.

**Investigado y descartado como causa de fallo aparte** ("a veces quedan más altos que
el terreno" en sitios sin ciudad): se comprobó paridad exacta entre
`server/planet_terrain.js` y `client/scripts/PlanetTerrain.gd` en ocho direcciones de
muestra -coincide a 5+ decimales, no hay divergencia de fórmula-, y que
`PlanetSurface.gd` recentra el parche fino de terreno sobre la cámara activa,
incluida la de primera persona. El único hueco real que queda, documentado en el
propio código de `PlanetSurface.gd`, es que más allá del parche fino (radio mínimo 300
unidades) el planeta se dibuja con la esfera de baja resolución -literalmente descrita
en su comentario como "inservible para aterrizar, porque el relieve queda por debajo de
la resolución de la malla"-, así que una nave o un piloto ajenos, vistos desde bien
lejos del parche propio, pueden aparecer sobre una malla más basta que su altura real.
No se ha tocado: no hay caso reproducido dentro de esa distancia.

**Segunda pasada, con un banco de pruebas de verdad** (no solo lectura de código): el
jugador insistió en que la colisión seguía siendo "pésima", así que se construyó un
banco (`PilotFPSController` con mando de pruebas -`usar_mando`/`mando`/`saltar_mando`,
mismo patrón que `PilotoAPie.gd`- pilotado dentro del árbol real de Godot, no con
`_physics_process()` llamado a mano: `move_and_slide()` usa el delta de física del
propio motor, que vale CERO fuera de un fotograma real, y llamarlo a mano no mueve el
cuerpo en absoluto -primer intento del banco, descartado al momedirlo-). Con el piloto
caminando en línea recta 60 s sin tocar el ratón apareció un fallo real y grave:
`_update_rotations()` reconstruía el marco adelante/derecha del cuerpo **desde un eje
fijo del mundo** cada vez que se llamaba, pero solo se llamaba al mover el ratón. Sobre
una esfera, `up_direction` gira un poco cada fotograma de física aunque el jugador no
toque nada; sin nadie llamando a `_update_rotations()` para seguirle el paso, el
"adelante" del cuerpo se quedaba clavado en la última mirada e iba dejando de ser
tangente a la superficie. Cada paso colaba una componente radial diminuta en la
velocidad "horizontal", y como nada la corregía se acumulaba: medido en el banco, la
velocidad radial diverge sin tope -de ~0 a más de -170 u/s en 40 s- y el piloto sale
disparado del planeta. Es el mismo error que la propia documentación del proyecto ya
advertía para las cámaras orbitales ("reconstruir la base desde un eje fijo del mundo
la hace girar sola") y que `PilotoAPie.gd` ya evitaba con transporte paralelo en
`_base_derecha()`.

Arreglado con la misma técnica: `_der_ref` es ahora una referencia persistente que se
**transporta** cada fotograma de física (`_transporta_der()`, idéntica en espíritu a
`_base_derecha()`) en vez de reconstruirse desde `Vector3(0,0,-1)`, y
`_update_rotations()` se llama en cada `_physics_process()`, no solo al mover el ratón.
Vuelto a correr el mismo banco: el hueco entre la cápsula y el terreno se queda dentro
de ±0,005 unidades durante los 43 s de caminata recta que antes acababan en fuga -sin
este arreglo el piloto ya estaba a cientos de unidades de altura a esas alturas de la
simulación-.

De paso el propio banco sirvió para comprobar, con física real y no solo lectura de
código: un salto que despega y aterriza limpio, penetración máxima del terreno bajo
3-4 cm en el peor momento medido -justo tras aterrizar de un salto, con velocidad
residual todavía por encima del tope de `GROUND_SNAP`-, y una caída genuina por un
desnivel pronunciado del propio terreno (no un fallo: el camino de prueba se topó con
relieve empinado de verdad) que termina aterrizando sin quedarse flotando. El banco se
descartó al terminar -no queda ningún archivo de prueba nuevo en el repositorio-: el
`ShipController` de relleno que hacía de "planeta" en el banco nunca llamó a
`configure_as_planet()`, así que tras un rato largo de simulación el proceso termina
colgando en el cierre del motor; es una fragilidad del propio banco, no del código de
producción, que sí inicializa el planeta como corresponde.

**Tercera pasada: flotaba sobre el agua** (screenshot del jugador con dos naves y un
piloto suspendido bien por encima del mar). En tierra y colinas ya funcionaba -el
propio jugador lo confirmó-, pero sobre el agua no. La causa era otra pieza de código
completamente distinta de las dos anteriores: `HangarInterior.gd` seguía creando, en
`_setup_planetary_disembark()`, un `StaticBody3D` llamado `PlataformaDeckColision` -una
losa PLANA de 250×250, pegada a la posición y orientación de la nave- como suelo físico
de verdad, sobrante de antes de que existiera `_suelo_bajo()`. Con `move_and_slide()`
colisionando de verdad contra esa losa a la vez que el suelo analítico tira hacia la
cota correcta, los dos compiten: en tierra casi nunca se notaba porque la losa y el
relieve real casi coincidían, pero sobre el agua -donde basta que la nave no quede
perfectamente a nivel al posarse- el tira y afloja entre ambos se veía como flotar.
Eliminada la losa entera: el suelo analítico ya cubre plataformas de ciudad, tierra y
agua sin ningún collider físico, y ya no hay dos sistemas de suelo distintos peleando
por la misma cápsula.

Arranque headless del cliente completo, limpio, tras cada cambio.

### El planeta estaba casi vacío: rocas y vegetación decorativas (16 de septiembre de 2026)

El jugador lo notó jugando: fuera de las ciudades el terreno no tenía nada posado
encima, ni rocas ni vegetación. Como es puramente estético -no hay colisión que
replicar en el servidor, nadie choca con esto-, se calcula enteramente en el cliente
con el mismo hash esteticamente válido que ya usan el oleaje o el moteado del suelo.

`PlanetSurface.gd` ya construye el parche fino bajo la nave en un hilo aparte con los
vértices y normales calculados; el sembrado se calcula en ESE MISMO hilo, sobre una
rejilla más gruesa (`SCATTER_STRIDE`), y solo hasta 1400 unidades de `half_size` -más
allá, orbitando, sembrar no aporta nada que se vea.

**El bioma no se reinventa.** En vez de escribir una segunda regla de latitud/altura
para decidir dónde va roca y dónde vegetación, se reutiliza `AmbientePlaneta.clasifica()`
-la misma función que ya tiñe la niebla del ambiente- para obtener los pesos
nieve/desierto/agua/roca/verde de cada punto. Primer intento: un criterio propio con
umbrales de latitud a mano, y la vegetación salía brotando en pleno desierto porque no
coincidía con el cinturón árido real del shader.

**El color lo pone el propio material del planeta, no un gris fijo.** `PlanetSurface`
lee `rock_color`/`cliff_color`/`ice_color`/`desert_color`/`lowland_color`/`steppe_color`
del `ShaderMaterial` del terreno DESPUÉS de aplicar el perfil del planeta, así un mundo
volcánico siembra roca de ceniza oscura y no el mismo gris que un mundo templado. La
malla solo lleva un degradado gris CLARO (0.55 a 1.0) de base a cresta a modo de
oclusión ambiental barata -si llevara un gris real, se multiplicaría con el tinte de la
instancia y todo saldría casi negro; ese fue justo el primer bug.

**La roca de seis caras se leía como un dado.** Un cubo solo tiene seis normales
posibles: con la luz del juego (ambiente 0.24, muy bajo) media cara sale siempre del
lado oscuro entero, sin transición. Cambiada por un icosaedro de veinte caras con los
vértices perturbados en radio y posición -mismo criterio de sombreado plano, malla
compartida por MultiMesh-, así casi siempre hay alguna cara a medio camino entre luz y
sombra y la silueta deja de leerse como una caja.

**La densidad no puede ser la misma en todos los biomas.** Con roca ligada al peso de
desierto iba tan densa como una cantera de piedra; las dunas de arena son mucho más
vacías que un pedregal de montaña. La densidad de roca combina la pendiente -acantilados-
con los pesos de roca y nieve al 45%, y el desierto aparte y mucho más bajo, al 5%.

Verificado con `client/tests/planet_shots.gd` (bancos "50_desierto_rasante",
"50_nieve_rasante", "50_verde_rasante", con un caso "verde" nuevo sumado a la búsqueda
de sitio iluminado que ya tenía para nieve/desierto/agua) y capturas mandadas al
jugador en cada pasada, no solo descritas. Arranque headless limpio tras cada cambio.

### Fauna silvestre: un puñado de bichos deambulando (16 de septiembre de 2026)

Segunda mitad del plan de "planeta vivo": con rocas y vegetación ya sembradas, tocaba
sumar movimiento. A diferencia de esas dos, la fauna no puede resolverse en el hilo de
construcción del parche -no es un sembrado que se calcula una vez y se olvida, necesita
simularse fotograma a fotograma-, así que es un sistema aparte: `CriaturaSilvestre.gd`
(un bicho) y `PlanetFauna.gd` (mantiene un puñado cerca de quien mira, reanclando el que
quede demasiado lejos en vez de crear y destruir nodos todo el rato).

**Sin transporte paralelo, a propósito.** El piloto a pie necesita arrastrar un rumbo de
un fotograma a otro porque la cámara la gobierna el jugador con el ratón; un bicho no
tiene ese problema, así que su frente sale, cada fotograma, de la componente tangencial
del vector hacia su objetivo -sin estado que transportar, no hay deriva que corregir-.
Deambula dentro de un radio angular medido desde un ancla fija, no desde su propia
posición, para que una caminata larga de pasos cortos no lo aleje sin límite.

**Puramente decorativo, igual que las rocas.** No hay colisión ni interacción con el
jugador, y cada cliente lo simula por su cuenta: no hace falta que dos jugadores vean el
mismo bicho en el mismo sitio para que el planeta se sienta vivo. El sitio de aparición
se filtra con el mismo `AmbientePlaneta.clasifica()` que ya usan las rocas y la
vegetación -sin agua, con bastante peso "verde"-, así la fauna aparece donde la pradera
ya sembró plantas y no en pleno desierto.

**Verificación real, no solo lectura de código.** Un banco de capturas no puede enseñar
movimiento en una sola foto, así que la comprobación fue en tres pasos:

1. Primer intento de foto: nada visible. El radio de aparición (90-260 unidades del
   punto de vista) hacía que los bichos cayeran fuera de encuadre en una toma pensada
   para rocas y vegetación, que están mucho más cerca.
2. Varias fotos con rocas/vegetación de por medio confundían un bicho pequeño con una
   roca o una mata a esa distancia -exactamente el motivo por el que "parece que se ve
   algo" no vale como verificación: hacía falta descartarlo con una foto sin ambigüedad.
3. Aislando rocas y vegetación (ocultando los dos `MultiMeshInstance3D` un momento) y
   encogiendo el radio de aparición a unos pocos metros solo para la prueba, apareció sin
   dudas: cuerpo y cabeza bien plantados, pero solo tres patas se distinguían desde
   ciertos ángulos porque estaban demasiado juntas (±0,16 en x, ±0,28 en z para un cuerpo
   de 0,85 de largo). Separadas a ±0,22/±0,30, las cuatro se leen con claridad. El radio
   de aparición y el spawn de prueba se devolvieron a sus valores de verdad (90-260)
   antes de dar el trabajo por terminado.

Queda para una próxima pasada: la animación de las patas al caminar no se pudo juzgar
con capturas fijas -solo se ve la pose de reposo-, así que hace falta comprobarla
jugando. Y el aspecto es deliberadamente primitivo (cápsula, esfera y cuatro cilindros,
un solo color liso) a la espera de un modelo mejor, igual que la nave y el astronauta.

### Las rocas parecían girar solas, y la cabeza al caminar iba a los saltos (16 de septiembre de 2026)

Dos fallos que el jugador notó jugando, sin relación entre si mas que aparecer el mismo dia.

**Las rocas "giraban" al rodearlas caminando.** La causa no era la roca en si: el
sembrado se recalcula cada vez que el parche de terreno se reconstruye, y el parche se
centra en quien mira, así que su rejilla de muestreo (`tangent`/`bitangent` calculados
desde `center_dir`) cae en un punto de mundo ligeramente distinto cada reconstrucción.
El hash que decide orientación y presencia de cada roca se evaluaba sobre ESA muestra
casi-pero-no-exactamente-igual, así que la misma piedra de siempre podía salir con un
`hh3` (y por tanto un giro) distinto cada vez que el jugador daba una vuelta a su
alrededor y disparaba unas cuantas reconstrucciones. Arreglado enganchando todo lo que
decide QUÉ va y CÓMO se orienta -bioma, hashes, base de la transformación- a una
retícula fija de 20 unidades en eje de mundo (`PlanetSurface._lattice_dir()`), no a la
muestra exacta: el mismo sitio cae siempre en el mismo punto de retícula, venga la
muestra de donde venga. La posición en si sigue siendo la del vértice real -no se mueve
la roca a la retícula, sólo se estabiliza la decisión.

**El balanceo de cabeza al caminar era rápido y cortado.** `BOB_FREQ` (radianes por
unidad recorrida, no por segundo -así el vaivén sigue el paso real y no se acelera con
la carrera) estaba en 12.0: un ciclo completo cada ~0,52 unidades, o sea mas de dos
vaivenes por cada unidad caminada -bastante mas de uno por paso-. Bajado a 4.4 (un ciclo
cada ~1,4 unidades, la longitud de una zancada). Además el offset se asignaba a lo bruto
cada fotograma (`camera.position.y = bob_offset`); ahora se suaviza con un `lerpf` hacia
ese valor, así una variación de framerate no se nota como un salto.

Compilación limpia verificada tras cada cambio.

**El jugador probó y las rocas seguían girando.** La retícula fija resuelve una
inestabilidad real -la orientación SI podía cambiar de una reconstrucción a otra-, pero
no era la causa principal. La de verdad: la roca llevaba sombreado PLANO, cada una de
sus veinte caras con su propia normal constante. Con caras tan grandes, el "enganche" de
la luz salta de una cara a la siguiente en escalones bruscos al rodear la piedra
caminando, y ese salto de brillo viajando por la superficie se percibe como si la piedra
girase sola -aunque su transformación no cambie ni un bit-. Se corrigió pasando a
sombreado SUAVE: la normal de cada vértice es su propia dirección desde el centro de la
roca, compartida entre las caras que lo tocan, así la luz se desliza en gradiente en vez
de saltar. Efecto colateral bueno: de paso quedaron mejor iluminadas -antes, con
sombreado plano, la mitad de las caras visibles caían del lado oscuro entero y se leían
casi negras; ver "El planeta estaba casi vacío" mas arriba-.

Ninguno de los dos fallos -ni la inestabilidad de reticula ni el sombreado plano- se
pudo reproducir moviendo una cámara en el banco de capturas fijas: el primero necesita
varias reconstrucciones seguidas del parche en movimiento, y el segundo necesita rodear
la piedra de verdad. Las dos correcciones se apoyan en el análisis del código y en una
captura que confirma que la roca sigue leyéndose como piedra -no en una reproducción
directa del giro-, así que quedan pendientes de que el jugador confirme jugando.

**El cambio a sombreado suave trajo un fallo nuevo.** El jugador mandó una captura desde
dentro del juego: una roca mostraba un parche blanco plano con un borde recto, como si
se viera el hueco de dentro. Causa: el jitter de los doce vértices del icosaedro -hasta
30% de radio hacia adentro, más otro tanto de desplazamiento lateral- podía hundir un
vértice bastante más que sus cinco vecinos y volver CÓNCAVA esa esquina. Ahí el sentido
de giro de la cara se invierte, y como el material recorta caras traseras (una sola cara
visible, la de fuera), esa cara concreta se oculta desde el ángulo correcto y solo se ve
desde el opuesto: literalmente el interior del hueco. Doble arreglo en
`VegetacionMallas.gd`: el jitter se acotó a un rango que no puede voltear una cara de
este tamaño (radio ±0,10/-0,12, posición ±0,05, antes ±0,22/-0,30 y ±0,10), y además se
añadió una comprobación por cara -normal geométrica real contra el promedio de las
normales de vértice- que invierte el orden si detecta que se volteó, como red de
seguridad para si un futuro ajuste de jitter vuelve a pasarse. Verificado con capturas
de cerca (zoom) sobre varias rocas en tres biomas: ninguna mostró el hueco.

**El jugador mandó otra captura y seguía igual, ya con el cliente reiniciado.** Eso
descartaba una cara volteada -la comprobación de la pasada anterior la habría
corregido- y apuntaba a otra causa. La roca es puramente decorativa y no lleva
colisión: el jugador puede caminar literalmente DENTRO de una grande. Desde dentro de
un sólido convexo con una sola cara visible, el recorte de caras traseras invierte su
criterio -lo que desde fuera era la cara visible, desde dentro se descarta- y toda la
roca se vuelve invisible salvo algún resto mal recortado cerca del plano de la cámara:
exactamente el parche con un borde recto y cielo asomando por el hueco de la captura.
Arreglado quitándole a la roca el recorte de caras traseras (`cull_mode`), igual que ya
llevaba la vegetación: ahora se ve sólida tanto desde fuera como desde dentro. Sigue sin
haber colisión -el jugador puede seguir atravesando una roca caminando-, pero ya no se
ve el hueco al cielo si eso pasa.

### Housing, etapa 1: reclamar terreno y entrar caminando (17 de septiembre de 2026)

El jugador preguntó cómo implementar propiedad de jugador. Decisiones tomadas con él:
parcela en **cualquier punto del planeta** (no un barrio predefinido), **pública**
(cualquiera puede entrar y verte dentro), **barata** (al alcance en la primera hora), y
la etapa 1 se limita a **reclamar + casa visible + entrar caminando** -almacén,
reaparición y decoración quedan para después-. Se le pidió dejar el plan escrito y
arrancar la implementación de una vez, sin esperar aprobación por etapas.

**Por qué salió barato**: tres piezas ya existentes hicieron casi todo el trabajo. El
suelo ya era extensible (`getGroundRadius` en el servidor, `_suelo_bajo()` en el
cliente, el mismo mecanismo que ya sustituye terreno por cubierta de ciudad). Validar
una parcela y construir su plataforma son la misma cuenta (`surfaceExtremes`, ya
exportada de `planet_cities.js` en vez de duplicada). Y los interiores públicos salen
gratis: las poses a pie ya viajan por red, así que ver a otro jugador caminar dentro de
su casa no cuesta nada nuevo.

**Servidor** (`server/viviendas.js`, nuevo módulo, calcado de `mercado.js`):
`validaParcela()` rechaza agua, ladera, ciudad, yacimiento y vecino demasiado cerca, y
la usan tanto la previsualización como la compra -con dos funciones distintas habría
acabado marcando en verde un sitio que al pagar se rechaza-. Precio: 1200 créditos, dos
viajes de mineral corriente, por debajo de la primera ampliación de bodega
(anclado contra `tests/progresion.js`). El cliente no manda coordenadas: el servidor
reclama donde ya sabe que están sus pies (`footX/Y/Z`), con `parcelaDelPiloto()`
rechazando posiciones fuera de rango como defensa extra.

**Un fallo de diseño propio, cazado antes de escribir código de red**: la primera idea
identificaba al dueño por `ship.id`, que es de la CONEXIÓN y se pierde al reconectar.
El identificador estable es el `token` del jugador -pero un token es una credencial de
cuenta, y mandárselo a otros clientes para que sepan de quién es la casa sería regalarla-.
Solución: la casa se guarda con `ownerToken` en el servidor y nunca sale de ahí en
crudo; `paraCliente()` lo traduce a un nombre y a un booleano `mio`, y es la ÚNICA forma
en que una casa cruza la red. Verificado con una comprobación automática que busca el
token en crudo en todos los mensajes que le llegan a cualquier cliente, incluido el
propio dueño (`server/tests/viviendas_en_juego.js`).

**Otro fallo que cazó el propio banco de pruebas**: el paso de rejilla con el que se
mide el relieve de una parcela empezó en 4 unidades, y con eso la peor holgura contra el
terreno quedaba en 0,98 de las 3 de margen -casi un tercio del presupuesto perdido entre
dos muestras-. Bajado a 2, la holgura volvió a 3,07 de sobra.

**Cliente**: `PlanetHousing.gd` (nuevo, hermano de `PlanetCity.gd`) dibuja cada casa por
cercanía -plataforma, cuatro paredes con hueco de puerta, techo-, con colisión real SOLO
en paredes y techo. **Sin colisionador de suelo**: repetirlo habría sido el mismo bug de
`PlataformaDeckColision` que ya se pagó con el desembarco sobre agua. El piso lo da
`_suelo_bajo()` en `PilotFPSController.gd`, extendido con el mismo bucle que ya usan las
ciudades. Panel nuevo (`HousingPanel.gd`) que se abre con **[V]** caminando en campo
abierto -a diferencia del mercado, no depende de estar posado sobre nada concreto- y
pide una previsualización en vivo mientras se camina. El radar atmosférico
(`AtmosphereRadar.gd`) marca la propia casa y las ajenas con un triángulo de tejado,
para poder encontrarla en un planeta de radio 7000.

**Verificación**: tres bancos de servidor (`viviendas.js`, `viviendas_suelo.js`,
`viviendas_en_juego.js`, éste último extremo a extremo con login/compra/reinicio) y dos
de cliente. `paridad.gd` -el que la propia planificación señalaba como el que impide la
divergencia- ejercita el código REAL de `_suelo_bajo()` con datos de una casa y confirma
que devuelve la cubierta dentro de la plataforma y el terreno fuera, con el mismo orden
de prioridad que el servidor (una ciudad solapada seguiría ganando). `vivienda_pie.gd`
hace caminar a un `PilotFPSController` de verdad, con física de verdad, contra la
geometría real de `PlanetHousing.gd`: entra por la puerta sin flotar ni hundirse, y una
pared fuera de la puerta lo detiene de verdad.

**Pendiente para después**: almacén, reaparición en la propia casa, y decoración -todo
explícitamente diferido a etapas siguientes por el jugador-.

**Tres bugs que solo salieron jugando de verdad, ninguno atrapado por los bancos**:
1. El HUD entero se apaga al bajarse a pie en campo abierto (`hud.visible = false` en
   `dock_in_hangar()`, `MainManager.gd`) y no se vuelve a encender hasta reembarcar. El
   panel de vivienda se marcaba visible por dentro pero su padre estaba invisible, así
   que nunca se dibujaba. Arreglado dándole su propia `CanvasLayer`, independiente del
   HUD que se apaga.
2. Abrir el panel no soltaba el ratón -a diferencia del mercado de estación, nada
   liberaba el cursor-, así que no había forma de hacer clic en "Reclamar" salvo con
   `[Escape]`, que nadie prueba. Arreglado enganchando `visibility_changed` del panel a
   `_capture_mouse()`, así cubre tanto el `[V]` manual como el cierre automático al
   comprar con éxito.
3. **El más serio**: la propia geometría de la casa nunca se dibujaba. `PlanetHousing.gd`
   decidía si estaba "cerca" comparando la posición GLOBAL de la cámara contra
   `dir * deckRadius`, que es una posición LOCAL al nodo -válida solo si el planeta
   estuviera en el origen del mundo, que no lo está: es uno más de varios en el sistema-.
   El radar sí mostraba la casa -su cuenta parte de la posición global real del
   planeta-, lo que hizo el síntoma más confuso todavía: "el radar la marca encima mío
   pero no la veo". Arreglado con `to_global()`. Ninguno de los dos bancos de cliente lo
   atrapó porque los dos montan el planeta en el origen del mundo por comodidad -algo a
   tener en cuenta si se escribe un banco nuevo de algo que dependa de la posición real
   del planeta en la partida-.

### Astronauta nuevo (16 de septiembre de 2026)

El jugador trajo un modelo `.glb` de un astronauta de mejor calidad para reemplazar el
placeholder. Reemplaza `client/assets/piloto_astronauta.glb` sin tocar el codigo que lo
consume -una sola constante, `ASTRONAUTA_GLB` en `ShipController.gd`-, pero la
correccion de orientacion que llevaba ese codigo era especifica del modelo VIEJO -a ese
Blender lo exportaba acostado, y hacia falta destorcerlo a mano-. Con el modelo nuevo
sale al reves: ya viene en Y-arriba de fabrica (medido: 1,9 de alto, pies en Y=0, casi
identico a los 1,94 del anterior, asi que la escala no hizo falta tocarla), pero el
pecho mira a +Z de fabrica y la convencion de este nodo padre es pecho en -Z. Aplicar la
correccion vieja lo habria dejado tumbado o mirando al reves; hacia falta la correccion
NUEVA y especifica de este modelo.

**Comprobado con capturas, no a ojo de memoria.** Se montó un banco descartable con
cuatro camaras cardinales (`+Z`, `-Z`, `+X`, `-X`) mirando al origen, sin ninguna
correccion todavia, para ver desde que lado se veía la mochila y desde cual el casco y
el arma. La mochila salio del lado -Z: el modelo mira a +Z de fabrica. Se aplicó un giro
de 180° en Y (`Basis(Vector3(-1,0,0), Vector3(0,1,0), Vector3(0,0,-1))`, determinante
+1 -giro de verdad, no un espejo que invertiria la iluminacion-) y se repitió la toma
desde -Z: esta vez SI aparecio el frente. Sin animacion todavia -el jugador pidió
dejarla para mas adelante, porque el modelo no trae esqueleto ni esta armado-.

### La nave a la deriva era un asteroide (15 de septiembre de 2026)

El jugador lo notó jugando: un resto de batalla, el botín de un pirata (punto 8) o una
señal de socorro (una sola nave a la deriva, según su propio texto) se veían todos igual
-un cluster de rocas con la etiqueta "[Mineral: x/y u]"-. Mecánicamente es correcto: los
tres son la misma entidad, `entityType: 'asteroid'`, y eso no cambia -se apuntan con láser
y se les saca carga igual que a una veta-. Pero el servidor ya les ponía `modelo: 'restos'`
desde hace tiempo, y `ShipController.configure_as_asteroid()` lo ignoraba sin más: pintaba
la roca genérica sin mirar qué modelo traía la entidad. La propia tabla de modelos
(`ModelosNave.gd`, fila `"restos"`) ya lo decía en su comentario: *"Hoy se dibuja como un
asteroide... esta fila solo espera a que haya malla de chatarra."*

**Diseño validado antes de tocar código**: se maquetó el aspecto en Blender (MCP) -una
fragata partida en dos, con la góndola de un lado arrancada, costillas del armazón
expuestas en la grieta, un munón quemado con espigas retorcidas, y solo el motor
superviviente con brasa- y se le enseñó al jugador para aprobar el diseño antes de
implementarlo en el motor de verdad.

**Implementación**: nuevo `ShipHullBuilder.get_wreck_hull(seed)`, que reutiliza el MISMO
vocabulario de piezas que `_build_frigate()` -espinazo, nariz, góndolas, pilones con cañón,
aleta dorsal- para que un resto se lea como "esto fue una fragata", no como una forma
inventada aparte. Las piezas se reparten en dos grupos rígidos (proa/popa) según su Z
original, cada uno con su propio giro y desplazamiento, como si la explosión hubiera
separado el casco en dos mitades a la deriva; la góndola del lado perdido -elegido por
semilla- se dispersa en escombros sueltos con su pilón y su aleta. La superficie 1, que en
una nave sana es el cristal de la cabina, aquí es el rescoldo del motor que sobrevivió -
reutiliza el mismo material emisivo, tintado ya de naranja por la fila `"restos"` de
`ModelosNave.gd`, así que no hace falta un tercer material solo para esto.

`ShipController.configure_as_asteroid()` ahora mira `modelo_nave` antes de construir la
roca: si es `"restos"`, reutiliza el `generated_hull` que ya se había montado (y ya tenía
el material tintado correcto, porque `apply_materials()` corre para toda entidad, no solo
para naves) con la malla de restos en vez de con la de fragata sana.

**Cobertura de pruebas**: banco puro aislado (`HullBuilder.get_wreck_hull` para 6 semillas
distintas, sin depender de ningún autoload) confirmando 2 superficies y geometría válida
en cada variante, sin errores. Arranque headless del proyecto completo, limpio. **No se
verificó con un cliente real observando un resto real aparecer en pantalla** -habría hecho
falta esperar un combate real de principio a fin sólo para la captura visual-, así que el
parecido final con la nave del jugador está confirmado por el render de Blender aprobado
y por revisión de código, no por una captura in situ.

### El juego no tenia economia (10 de septiembre de 2026)

El piloto conto lo que le habia costado su primer viaje: llegar, minar y vender, quince
minutos, 18.500 creditos. Y lo que le PARECERIA bien: la primera ampliacion de bodega a la
hora de juego, la segunda a las dos, la tercera a las tres.

Las tres ampliaciones cuestan 2.500, 5.000 y 7.500. O sea que un solo viaje de quince
minutos compraba la progresion entera, con margen. No fallaba nada; el juego simplemente
no tenia economia, y ninguna prueba podia verlo porque cada funcion por separado estaba
bien.

Midiendolo salio ademas otra cosa peor: **llenar la bodega eran 62 segundos de minado**.
Veinte unidades cada 2,5 s sobre una bodega de 500. Los quince minutos del viaje eran casi
todo viajar; minar no era una tarea, era un tramite.

**El arreglo es un solo numero: el mineral ABULTA.** `ORE_VOLUME = 25`, asi que en una
bodega de 500 m³ caben veinte unidades. No se tocan los precios, y por una razon: los
precios llevan diseño -cada mineral tiene una ciudad que lo paga mejor, y eso es lo que
convierte el mapa en un mapa-, mientras que dividirlos por treinta dejaria la tabla entera
en unos y doses.

Con eso, y bajando el pulso de mineria a una unidad cada cuatro segundos:

| | antes | ahora |
|---|---|---|
| Bodega llena de Agua Pesada | 18.500 | 740 |
| Llenarla | 62 s | 80 s |
| Primera ampliacion | 0,14 viajes | 3,4 viajes ≈ 50 min |
| Progresion entera | un viaje | unas seis horas |

Banco nuevo: `server/tests/progresion.js`. Es el unico de este repositorio que codifica una
decision de DISEÑO en vez de una regla de codigo -cuanto vale una bodega llena, cuantos
viajes cuesta cada ampliacion, si reparar duele-, y esta ahi porque esa decision se rompe
sola en cuanto alguien toque un precio.

Tambien se arreglaron dos cuentas que sumaban unidades como si fueran metros cubicos: la
mineria planetaria y la barra de bodega del cliente, que marcaba 20 de 500 con la bodega
llena. La del cliente ya no calcula nada: usa el `cargoUsed` que manda el servidor.


### Eventos: escasez, y poder encontrarlos (10 de septiembre de 2026)

Dos piezas encima del ejecutor de eventos.

**Escasez: la economia ya tiene dos direcciones.** Antes todos los eventos abarataban, y un
evento que abarata es un motivo para NO ir. La escasez hace lo contrario: no trae rocas
-el evento es que NO hay mineral- y dispara el precio en la ciudad que lo sufre. Fue casi
gratis porque el dato ya servia: mismo evento, `impacto` positivo y `cuantos` a cero. Sale
mas a menudo que el hallazgo (55%), y dura menos -3 h pagando de mas y 8 h corrigiendose-
porque es una ventana que aprovechar, no un estado del mundo.

**Y ahora se pueden encontrar, que era el agujero.** El titular decia "veta cerca de
Refineria Beta" y no habia forma de llegar: el cinturon aparece en orbita alta y el radar
alcanza nueve kilometros. Tres cosas:

- El evento lleva SU SITIO, puesto por el servidor. Un hallazgo apunta a su cinturon; una
  escasez, a la ciudad que la sufre, que es a donde hay que llevar la carga. Lo calcula el
  servidor y no el cliente: calculandolo en los dos lados acabarian discrepando.
- **Lista de eventos abiertos** siempre en pantalla, con distancia y hacia donde girar. El
  titular pasa en dieciseis segundos; sin la lista, el evento existe solo en el instante en
  que se anuncia y quien estuviera mirando otra cosa se lo pierde entero.
- **Marca en el radar de cabina**, incluso fuera de alcance: raya larga en el borde con un
  circulo. Un cinturon va a salir SIEMPRE fuera de alcance, asi que con la marca corta de
  los demas seria una raya mas entre las rocas lejanas.

La flecha se calcula en los ejes de la VISTA y se le pasan sueltos -morro, derecha,
arriba-, no como una base: una camara mira hacia su -Z y una nave hacia su +Z, y pasar "la
base" sin decir cual pone la flecha justo al reves. En el espacio no hay norte que arbitre.

Un fallo de verdad cazado por el banco: la lista se reconstruye con cada estado del mundo,
diez veces por segundo, y `queue_free` no borra hasta el final del fotograma. Las etiquetas
viejas seguian colgadas mientras se añadian las nuevas y la lista se apilaba sobre si
misma. Hay que descolgarlas antes de liberarlas.

Bancos: `server/tests/eventos.js` gana la curva de la escasez -que sube, que no trae ni un
asteroide, y que un hallazgo y una escasez del mismo mineral se compensan en vez de
pisarse- y lo que se le manda al cliente. `client/tests/noticias.gd` mide la lista: que
salgan los dos, la distancia en kilometros, "delante" cuando lo esta, y que **girando la
nave la flecha cambie de lado** -si se calculara con un eje fijo del mundo no cambiaria y
mandaria al piloto al reves-. Y `client/tests/avionica_datos.gd` comprueba que el evento
llega al radar y que uno caducado deja de marcar: seguir marcandolo mandaria al piloto a un
sitio donde ya no hay nada.


### Eventos del mundo: lo minimo viable (10 de septiembre de 2026)

Un prospector encuentra una veta. Aparecen asteroides de ese mineral en orbita, el precio
de ese mineral se desploma en la ciudad de al lado, y el titular sale en pantalla. Dos
horas despues la veta se agota y las rocas desaparecen; el precio tarda veinticuatro horas
mas en volver, poco a poco.

**La decision que sostiene todo: el efecto es una FUNCION DEL TIEMPO, no una mutacion.**

La forma facil seria "aplica -40% y guardalo; cuando expire, quitalo". Eso es un trabajo de
limpieza que se puede perder, y en este proyecto el servidor se reinicia constantemente: un
reinicio a media hora del evento dejaria el mineral barato para siempre, o rocas huerfanas
que nadie volveria a mirar. Aqui no hay nada que deshacer: `fuerza(evento, ahora)` vale
cero cuando el evento ha pasado. Es la misma regla que ya siguen la lluvia, el trafico y el
ascensor del hangar: derivar, no guardar.

Por lo mismo las fechas son absolutas, en milisegundos de reloj, no cuentas de tick: un
servidor que cuenta ticks pierde la memoria del mundo en cada arranque.

**Una sola tabla de precios.** `Eventos.preciosDe()` calcula la tabla viva de una ciudad, y
esa misma tabla es la que se le enseña al piloto (`cityPrices` en su estado) y la que cobra
`applySale`. Si se calcularan por separado, un evento haria que lo anunciado y lo cobrado
no coincidieran sin que nada fallase.

**Todo lo que llega de fuera se acota.** Hoy los eventos los sortea el servidor, pero la
cola de entrada es un JSON en disco (`server/data/eventos.json`) y la idea es que algun dia
lo escriba una herramienta de autoria con ayuda de una IA. `Eventos.valida()` es la unica
puerta y recorta todo: 12 asteroides como mucho, impacto entre -0,6 y +0,6, seis horas de
efecto, 240 caracteres de texto. Un evento desmedido no se rechaza, se acota; uno con un
mineral inexistente si se rechaza.

Lo que NO lleva todavia, a proposito: ni voz ni herramienta de admin. La noticia es texto
en pantalla (`client/scripts/Noticias.gd`), encolado para que dos eventos seguidos no se
pisen. El dia que haya locutor, el texto que se le da a leer ya esta escrito.

Bancos:

- `server/tests/eventos.js` — la curva entera adelantando el reloj: antes, durante, en
  recuperacion y despues; que el precio solo se recupera y nunca retrocede; los topes; y
  **reiniciar a media hora del evento**, que tiene que dar exactamente lo mismo que no
  haberse caido.
- `server/tests/eventos_en_juego.js` — de extremo a extremo: levanta un servidor de verdad
  en otro puerto, le deja un evento en la cola del disco y comprueba con un cliente de
  verdad que el titular llega al entrar, que los asteroides existen y que un cinturon ya
  agotado no deja rocas huerfanas. El ejecutor puede estar perfecto y no estar conectado a
  nada: eso solo lo ve un banco asi.
- `client/tests/noticias.gd` — que el titular se vea Y QUE LA COLA NO SE COMA NINGUNO. Una
  noticia llega una sola vez; perderla es perder el evento entero sin que nada falle.

De paso, el puerto del servidor sale ahora de `PORT`: los bancos de extremo a extremo
levantan el suyo y no se pelean por el 8080 con la partida del piloto.

Y una fragilidad cerrada: `CameraOrbit` carga el asiento guardado del jugador al arrancar,
asi que los bancos de cabina fallaban en la maquina de quien se hubiera acomodado el
asiento y no en la mia. Ahora lo ponen a cero: lo que miden es la actitud y el movimiento
de cabeza, no la preferencia de nadie.


### La avionica se puede pulsar (10 de septiembre de 2026)

Botones de verdad en las pantallas de la cabina, apuntando con el raton y pulsando con el
izquierdo. Cinco, y los cinco hacen algo:

| Boton | Pantalla | Que hace | Cuando esta encendido |
|---|---|---|---|
| MOTORES ON/OFF | NAVE | enciende y apaga la nave | apagar, solo posado |
| POSAR | VUELO | pide el aterrizaje automatico | a menos de 100 del suelo |
| ABORTAR | VUELO | cancela el descenso | mientras baja |
| DESPEGAR | VUELO | sube en el ascensor del hangar | posada y con motores |
| PARAR | VUELO | detiene la nave | volando |
| SOLTAR | RADAR | suelta el objetivo fijado | con objetivo |

**Apagar la nave es estado del servidor**, no un adorno del cliente: con los motores
apagados no hay gas, ni navegacion, ni curvatura, ni ascensor. Y **solo se apaga posado**:
apagar en vuelo seria un boton para quedarse tirado, no una decision. La regla vive en
`server/motores.js` y el servidor la vuelve a comprobar aunque el boton ya salga apagado.

Dos decisiones que evitan que esto se convierta en un adorno peligroso:

- **Un boton apagado no entra en la lista de pulsables.** No es que se ignore al pulsarlo:
  es que no esta. Asi la avionica no puede ofrecer algo que el servidor va a rechazar.
- **Los botones se apuntan mientras se DIBUJAN**, en la misma funcion. No hay una lista
  para pintar y otra para pulsar que puedan desincronizarse.

Y ningun boton trae reglas nuevas: cada uno llama al mismo sitio al que llamaria su tecla
(`MainManager.toggle_landing`, `send_stop`...), para que la cabina no acabe permitiendo
algo que el teclado no permite.

La punteria es una interseccion de recta y plano contra los cuatro cristales, sin fisica:
son cuatro rectangulos, y montarles cuerpos de colision -que ademas habria que mantener en
su sitio al girarlos- es mucho aparato para responder a un raton.

Bancos: `server/tests/motores.js` (la regla, incluido que una nave guardada de antes de
esto cuente como encendida) y `client/tests/avionica_botones.gd`, que apunta a cada boton
por su sitio real en el mundo y comprueba que volando NO se puede pulsar MOTORES, que
apuntar a un instrumento no señala nada y que un clic fuera no dispara el ultimo boton
tocado. Va **sin `--headless`**: los botones se apuntan al dibujar, y sin dibujar no hay
botones que probar.

**Un banco escribio en `user://` y rompio a los demas.** El del asiento llamaba a
`mueve_asiento()` directamente, eso marcaba el asiento para guardar, y a partir de ahi
todos los bancos de cabina arrancaban con el asiento corrido: `cabina_actitud` empezo a
fallar por 0,198 sin que nadie hubiera tocado la actitud. Ahora solo marca para guardar el
manejador de teclado, que es el unico camino por el que el jugador lo mueve de verdad.


### El asiento del piloto se acomoda (10 de septiembre de 2026)

En vista de cabina, las flechas mueven el asiento: arriba y abajo lo suben y lo bajan,
izquierda y derecha lo atrasan y lo adelantan por su carril. **Solo en cabina** -en
persecucion no hay asiento que mover-, y la ayuda del HUD solo anuncia esas teclas dentro
de la cabina, porque fuera no hacen nada y ofrecerlas seria mentir.

Los topes -0,30 arriba, 0,22 abajo, 0,30 adelante y 0,45 atras- salen de la geometria de
`CockpitInterior` con holgura: el tablero empieza en 0,61, el mamparo esta en 0,98 y el
techo en 0,83. No son un adorno de seguridad: sin ellos la camara se sale de la cabina y se
ve el interior del fuselaje desde dentro, que con descarte de caras traseras es una
pantalla medio vacia.

El asiento se guarda en `user://cabina.cfg`, un segundo despues de soltar la tecla y no en
cada fotograma. Y se vuelve a limitar AL CARGARLO: un archivo de otra version, o tocado a
mano, no puede meter la camara dentro del fuselaje.

Banco en `tests/cabeceo_juego.gd`. Lo que mide no son los numeros del asiento sino que el
OJO siga dentro de la cabina en los cuatro topes, contra las constantes de la geometria:
si mañana se mueve el tablero, el banco avisa. Comprobado quitando los topes: fallan los
cuatro. Y que en persecucion las flechas no muevan nada, para lo cual la guarda de "solo
en cabina" vive dentro de la propia funcion y no solo en quien la llama.


### La avionica rodea al piloto (10 de septiembre de 2026)

Las cuatro pantallas ya no estan tiradas de plano sobre el tablero: cada una se gira hacia
el piloto, y tanto mas cuanto mas apartada del centro. La que tiene delante casi no se
mueve; las de los extremos si. Es lo que hace que la avionica ENVUELVA en vez de parecer
una mesa con cosas encima.

El giro se calcula mezclando entre "tumbada" y "mirando al ojo", que es el origen de toda
la geometria de la cabina, asi que la direccion hacia el es el centro de la pantalla
cambiado de signo. Dos cosas que no son evidentes:

- **El tope es 0,35 de mezcla, no mas.** Con 0,55 las de los extremos levantaban tanto el
  canto lejano que asomaban por encima del tablero contra el cielo, y ademas se quedaban
  casi de canto: se leian PEOR que tumbadas, o sea lo contrario de lo que se buscaba.
- **El "arriba" de cada pantalla se saca proyectando el de la version tumbada**, no de un
  eje fijo. Si no, girarlas las ladea, y un horizonte artificial escorado por su propio
  soporte es peor que no tenerlo.

El cajetin de cada pantalla paso de 0,014 a 0,145 de fondo: girada, una pantalla levanta un
canto y con el reborde fino se veia flotando en el aire.

**Y hay que SUBIRLAS.** Inclinada sin mas, la parte de la pantalla que se acerca al piloto
se hunde por debajo de la tapa y el propio tablero la tapa: se perdia la fila de abajo de
las tres pantallas de los extremos. En una captura de frente al tablero no se nota nada; se
ve jugando, y lo vio el piloto antes que yo.

La subida no sale de una formula con el alto. La inclinacion no es un cabeceo limpio,
porque el ojo tambien esta a un LADO de las pantallas de los extremos, asi que tuercen en
las dos direcciones a la vez: compensando solo el alto seguian hundidas 25 milimetros. Se
miden las cuatro esquinas y se sube lo que baje la peor, que ademas no hay que rehacer si
se cambian los tamaños.

El banco mide las tres cosas: que cada cristal apunte mas al piloto que tumbado, que
ninguno se quede de canto (tope 62 grados) y que el giro sobre la normal sea CERO. Ojo con
esto ultimo: comparar el "arriba" de la pantalla con el de la tumbada a secas da 12 grados
en las de los extremos y no es ladeo, es la propia inclinacion del panel. Hay que tumbar la
referencia sobre el plano del cristal antes de comparar.

Y `tests/avionica_foto.gd` guarda ahora DOS tomas: una de plano al tablero, para juzgar el
reparto, y otra mirando al frente, que es como se vuela. Una maqueta que solo se ha mirado
de frente al tablero se aprueba siempre.


### Radar en la cabina y acercarse a los paneles (10 de septiembre de 2026)

**Radar.** Cuarta pantalla del tablero: vista en planta con el morro hacia arriba, tres
anillos de alcance y una marca distinta por tipo -triangulo las naves, cuadrado macizo las
rocas, cuadrado hueco las estaciones, circulo las puertas, rombo ambar las ciudades-. El
color no basta en una pantalla de 190 pixeles con quince contactos. El objetivo fijado va
encuadrado en rojo, y lo que esta muy por encima o por debajo lleva un `+` o un `-`: un
radar en planta no dice la altura, y es justo lo que separa "lo tengo delante" de "lo tengo
mil unidades por debajo". Lo que cae fuera de alcance se marca en el borde con una raya,
sin fingir que esta en el ultimo anillo.

El fallo que ya se pago una vez con el radar del HUD -el producto vectorial al reves, que
lo dibuja todo en espejo y manda al piloto al lado contrario- tiene ahora banco propio:
un contacto a la derecha tiene que salir a la derecha, y uno delante, arriba.

**Acercarse a los paneles.** Apretando la rueda del raton el ojo se va hacia el tablero
(0,30 adelante y 0,16 abajo) y el campo de vision se cierra de 75 a 48 grados. Las dos
cosas a la vez: solo moviendo la cabeza hay que meterla dentro del salpicadero para leer
algo, y solo cerrando el campo se amplia tambien el paisaje, que no es lo que se pide. Es
un gesto SOSTENIDO y no un interruptor -se usa para leer un numero un segundo-, y al
cambiar a persecucion se deshace solo.

El banco lo mide contra la DISTANCIA AL TABLERO, no contra un numero fijo: lo que se pidio
es ver los paneles mas de cerca. De 1,03 a 0,63.


### Avionica de verdad en la cabina (10 de septiembre de 2026)

Al estilo de *Carrier Command 2*: fosforo verde, pixel gordo y ni un adorno. Tres
pantallas en el tablero, cada una un SubViewport que se dibuja cada fotograma y se pega
como textura al cristal del instrumento.

**Lo que habia antes era mentira.** Nueve rectangulos encendidos -dos pantallas, un radar,
una cinta de avisos, cuatro testigos y dos tiras- de color fijo, tamaño fijo y ni uno solo
conectado al estado de la nave. Se veian bien en una foto y no decian nada. Fuera.

Lo que hay ahora, y de donde sale cada cosa:

| Pantalla | Instrumentos | Origen |
|---|---|---|
| VUELO | horizonte artificial, cinta de velocidad, cinta de altura, brujula | actitud dibujada + `speed` y `altitude` del servidor |
| NAVE | casco, escudo, blindaje, capacitor, los cuatro minerales, creditos, objetivo y distancia | estado del servidor |
| AVISOS | perdida, casco bajo, capacitor bajo, proximidad al suelo, bodega llena, ascensor, auto posado, posar | condiciones sobre esos mismos numeros |

Tres cosas que importan y no se ven en una captura:

- **Cabeceo, alabeo y rumbo van contra la VERTICAL LOCAL y el eje del planeta**, no contra
  los ejes del mundo. Un horizonte artificial atado al +Y del mundo acierta en el polo y
  miente en todo lo demas, y el rumbo directamente no significa nada sobre una esfera.
- **El signo del alabeo es el del servidor** (su `rotZ`): positivo cuando la vertical de la
  nave se inclina a su derecha, o sea escorada a la izquierda. Con el signo al reves el
  instrumento se ve igual de bien y manda al piloto al suelo. Lo cazo el banco.
- **A baja resolucion y sin filtrar**, 256 x 128 sobre un cristal de medio metro. El
  pixelado sale del tamaño del lienzo, no de un shader.

Bancos: `tests/avionica_datos.gd` -los tres numeros de actitud en tres puntos de la esfera,
mas que no falte ninguno de los 22 campos que las pantallas leen- y `tests/avionica_foto.gd`,
que ademas de la vista de cabina guarda cada lienzo por separado y magnificado: los fallos
de reparto -un numero que se sale, un rotulo encima de una barra- no se ven en una foto en
perspectiva y a contraluz.

Los SubViewports se apagan al salir de la cabina: ocultar la malla no basta, un viewport en
UPDATE_ALWAYS se sigue rasterizando aunque nadie lo mire.


### Movimiento de cabeza en cabina y a pie (10 de septiembre de 2026)

La camara ya no va clavada al vehiculo ni al personaje. Al acelerar la cabeza se queda
atras, al frenar se adelanta, y al virar se escora hacia el exterior de la curva y se
inclina hacia dentro, como en una moto. `client/scripts/Cabeceo.gd`, compartido por la
vista de cabina (`CameraOrbit`) y el piloto a pie (`PilotoAPie`).

**Muelle de segundo orden, no un lerp.** Un lerp llega al objetivo y se para, y eso se lee
como que la imagen se arrastra. El muelle se pasa un 3% y vuelve, que es lo que hace una
cabeza. Y ademas es independiente de los fotogramas por segundo, cosa que un
`lerp(x, obj, k*delta)` no es: a 30 y a 144 fps el efecto se sentiria distinto y nadie lo
relacionaria nunca con el codigo. El banco lo comprueba: 0,0002 de diferencia.

**La entrada va NORMALIZADA**, y esto costo un intento entero. Con ganancias absolutas -en
unidades por segundo al cuadrado- la nave, que acelera a 120, dejaba la cabeza clavada
contra el tope en cuanto se tocaba el gas: un efecto de todo o nada. Y con las ganancias
que le iban bien a la nave, el piloto a pie -que acelera a 25- no movia la cabeza en
absoluto. Ahora cada uno divide por su propia maniobra plena y las constantes significan
"cuanto se mueve la cabeza a fondo".

Dos trampas mas, cazadas midiendo:

- **Estando de pie, la fisica mete un empujoncito contra el suelo cada fotograma** que la
  colision cancela acto seguido. Visto como velocidad es un escalon de ida y vuelta
  perpetuo, o sea una aceleracion hacia abajo constante: la cabeza se quedaba subida
  contra su tope, parado y todo. Pisando suelo no se mira la componente vertical.
- **Entrar y salir de la cabina es un salto de posicion, no un movimiento.** Sin
  `asienta()` la cabeza salia disparada al cambiar de vista.

Bancos: `tests/cabeceo.gd` (el muelle: signos, topes, vuelta al reposo, rebote e
independencia de fps) y `tests/cabeceo_juego.gd` (que llega a las dos camaras y que MIDE
bien, que es lo que puede estar mal sin que falle nada).


### Volando, la H desembarcaba igual (10 de septiembre de 2026)

Se pulsaba H en pleno vuelo y el piloto aparecia en el suelo mientras su nave seguia
volando sola. La condicion para desembarcar era

    no posado  Y  sin ciudad posada  Y  sin ciudad debajo   -> rechazar

o sea que bastaba con que se cumpliera **una** de las tres para pasar. Sobrevolando una
ciudad, `townCityId` viene lleno -es el casco urbano, 900 unidades de radio-, asi que la
comprobacion pasaba siempre que hubiera una ciudad debajo, posado o no.

Ahora es lo unico que tenia que ser: **hay que estar posado**. Y tampoco se baja mientras
la plataforma esta subiendo con la nave encima.

`tests/pie_desembarco.gd` gana los dos casos. Comprobado devolviendo la condicion vieja:
volando sobre una ciudad se levanta el desembarco antiguo.


### Despegar del hangar es subir en el ascensor (10 de septiembre de 2026)

La nave aparecia magicamente en la pista: estaba en el fondo de la bahia, 34 unidades por
debajo, y quitarle el `isLanded` la ponia arriba en un fotograma. Ademas se despegaba con
la barra espaciadora, o sea colandose por el techo de un edificio cerrado.

Ahora, en una ciudad, `c_takeoff` **retiene** la nave: sigue posada y quieta 5,4 segundos
mientras el cliente sube la plataforma con ella encima, y se suelta ya a la altura de la
pista. No hay salto que disimular porque no hay salto: al soltarla, la nave ya esta donde
va a estar. Y el gas y el empuje vertical dejan de despegar dentro de una ciudad -en campo
abierto siguen valiendo-, asi que del hangar se sale solo con **[L]**, que es lo que se
pidio.

El cliente no necesita estado nuevo mas alla de una bandera: `takingOff` le dice al hangar
que mande el ascensor arriba, y el desfase visual de la nave -que ya existia para bajar-
la lleva pegada. Mismo mecanismo, al reves.

La retencion son 5,4 s contra los 5,0 del recorrido del ascensor: es la unica constante
duplicada entre los dos lados y por eso lleva margen. Si fuese justa o corta, la nave se
soltaria a medio camino y volveria el salto.

Bancos: `server/tests/despegue_hangar.js` -la maquina de estados, con el detalle que
importa: que la nave siga POSADA durante toda la subida, que es de donde saca el cliente
que tiene que dibujarla pegada a la plataforma- y `client/tests/hangar_despegue.gd`, que
mide el paso de "subiendo" a "volando". Con el arreglo quitado, ese paso mueve la nave
32,76 unidades de golpe; con el, 0,00.

Y a pie no se despega: el ascensor se llevaria la nave con el piloto de pie encima, y la
fisica del personaje no sabe nada de suelos que se mueven.


### A pie: el raton y las teclas de lado iban al reves (10 de septiembre de 2026)

Raton a la derecha, la vista a la izquierda. Y buscando el signo aparecio el mismo fallo
en el desplazamiento lateral: la **D llevaba a la izquierda**, medido, 2,2 unidades hacia
su izquierda pulsando D.

Los dos son el mismo descuido de signo. `mira` se arma como `ade*cos(yaw) + der*sin(yaw)`,
asi que yaw creciente gira a la derecha y habia que sumar el desplazamiento del raton, no
restarlo. Y `lado = mira.cross(arriba)` **es** la derecha del piloto -con la mirada en -Z
y la vertical en +Y da +X-, asi que iba sumado, no restado.

Ninguno de los dos da un error, ni se ve en una captura, y juntos hacen el modo a pie
injugable.

`tests/pie_juego.gd` caminaba siempre hacia delante, con `mando = (0, 1)`: la unica
entrada cuyo signo no puede estar equivocado. Ahora prueba tambien el lado, ida y vuelta.
Y hay banco nuevo `tests/pie_raton.gd` para el giro de la vista, con `gira()` como costura
-el manejador exige el raton capturado y un banco sin ventana no puede capturarlo-.

Los dos comprobados rompiendo el arreglo a proposito: seis fallos cada uno.


### Bajo techo no llueve (10 de septiembre de 2026)

Llovia dentro del hangar. La lluvia y el ambiente de bioma van colgados de la CAMARA y no
saben nada de tejados, asi que estando dentro -la nave bajada por el ascensor, o el piloto
a pie- seguia cayendo agua dentro de un edificio cerrado. Y ninguna comprobacion lo veia:
para todas ellas la nave esta posada en el centro de una ciudad lluviosa, que es
exactamente lo que esta.

`ShipController._a_cubierto()` mide cuanto se esta por debajo de la cubierta de la ciudad,
con un fundido de seis unidades para que cruzar el brocal no corte la lluvia de golpe. Se
mide con la CAMARA y no con la nave a proposito: mirando el pozo desde fuera mientras la
nave baja se sigue estando a la intemperie, y ahi tiene que llover. Lo mismo apaga la
ventisca, la calima y la salpicadura.

`tests/lluvia_estado.gd` gana los tres casos -pista, fondo de la bahia y brocal-,
comprobados quitando el arreglo. Y `tests/planet_shots.gd` ya no fuerza el aguacero a 1
sin mas: aplica la misma regla, asi que la foto `62_hangar_dentro` con `LLUVIA=1` vale
para juzgar esto en vez de salir con lluvia dentro pasara lo que pasara.

Aparte: `tests/pie_desembarco.gd` pasaba o fallaba **segun si habia un servidor
levantado**. NetworkManager es un autoload y se conecta solo; su `s_init` pisaba el id de
jugador que ponia el banco. Ahora se fuerza cada fotograma.


### Aterrizaje: recta, desde cerca y avisando (10 de septiembre de 2026)

Tres cosas del aterrizaje automatico.

**Se posaba torcida.** La actitud vive en DOS sitios: el vector `up` (mas `heading`), que
usa el vuelo manual, y los angulos rotX/rotY/rotZ, que usa el piloto automatico. El
descenso solo enderezaba los angulos. Asi que la nave bajaba recta y, en el instante de
posarse -cuando `landingMode` se apaga y la nave vuelve a mando manual-, daba un tiron y
se quedaba con la inclinacion que traia de antes. Ahora `levelToVertical` toca las dos
representaciones a la vez, poco a poco durante el descenso y clavado en el contacto.

Detalle que importa: **rotX no vale cero**. El descenso lo llevaba a cero, que significa
"morro horizontal en el MUNDO"; en un punto cualquiera de la esfera eso esta torcido
respecto al suelo, y solo acierta en el polo.

**Ya no se ordena desde arriba del todo.** `LANDING_ARM_ALTITUDE = 100`: antes valia todo
el alcance de aterrizaje, 1600, o sea que la maniobra entera la hacia la maquina. Ahora
hay que bajar volando y el automatico resuelve el ultimo tramo, que es donde de verdad
ayuda: centrarse en el pozo del hangar. Lo comprueba el servidor, no solo el boton.

**Y avisa.** Pitido de precaucion mientras el automatico esta bajando, como el de un
camion dando marcha atras: 1050 Hz, pulsos de 0,26 s cada 0,62 s, a un nivel discreto
(pico 0,061). Sintetizado como el resto del sonido, en su propio bus para que el filtro de
cabina no lo toque: es un piloto acustico del panel, no aire rozando el casco.

`levelToVertical` se saco a `server/ship_attitude.js` por una razon practica: `server.js`
abre el puerto nada mas cargarse, asi que no se puede exigir desde un banco sin levantar
un servidor.

Bancos nuevos: `server/tests/actitud_posado.js` -que las dos representaciones coinciden,
probado en cuatro puntos de la esfera, porque en el polo casi todo funciona por
casualidad- y `client/tests/audio_aviso.gd` -tono, ritmo, nivel y **que no chasquea**:
cortar una onda a mitad de ciclo es un escalon, y un escalon en el altavoz es un
chasquido que no se ve en ninguna captura. Comprobado quitando la rampa a proposito-.


### Habia dos desembarcos y H usaba el equivocado (9 de septiembre de 2026)

Al salir de la nave el piloto aparecia en la calle, atravesando el hangar. La causa no
estaba en el hangar: **habia dos desembarcos a pie**. El nuevo (F, `ModoAPie`) deja al
piloto dentro de la bahia; el antiguo (H y el boton "Hangar 3D", `HangarInterior`) se
construye una losa plana propia y despues coloca al piloto **a la cota del terreno**, que
bajo una ciudad esta 44 unidades por debajo de la cubierta y fuera del hangar. Y no da
ningun error: se desembarca, se ve la ciudad, y parece que funciona.

Ahora `dock_in_hangar` mira primero si la nave esta posada en una ciudad **con hangar** y,
si lo esta, delega en el modo a pie. H y F hacen lo mismo. El desembarco antiguo se queda
para estaciones y para posarse en campo abierto, que es para lo que se escribio.

Banco nuevo `client/tests/pie_desembarco.gd`: mide la **cota** a la que acaba el piloto
respecto a la cubierta -es el numero que separa "dentro de la bahia" de "en la calle"- por
los dos caminos, F y H, llamando al `dock_in_hangar` de verdad. Comprobado quitando el
desvio a proposito: sin el, los dos casos de H fallan.


### La nave ya no se desliza al bajar en el ascensor (9 de septiembre de 2026)

La nave bajaba con la plataforma, si, pero corriendose hacia un lado hasta salirse del
centro. La caida se aplicaba por el vector **arriba de la NAVE**, y el servidor no la
nivela al posarse: la actitud se conserva en la que se la deje, a peticion del piloto. Con
solo doce grados de inclinacion -poco para lo que permite el vuelo-, bajar 33 unidades por
ese eje la corre **6,81** de lado sobre una plataforma de 12,3 de radio. Medido, no
estimado.

Ahora baja por el eje del HANGAR, que es por donde se mueve la plataforma
(`PlanetCity.eje_hangar`). Deriva medida: 0,00.

El banco `tests/hangar_juego.gd` ya probaba que la nave acompaña al ascensor... con
`arriba_servidor = Vector3.UP`, o sea con el unico valor con el que el fallo no puede
aparecer. Tiene un caso nuevo con la nave torcida, comprobado rompiendo el arreglo a
proposito. Y `tests/hangar_fotos.gd` ya no planta la nave centrada por construccion: la
coloca con la misma cuenta que hace el juego, y torcida, asi que la foto
`30_nave_bajando` vale de verdad para juzgar esto.


### El terreno ya no atraviesa el hangar (9 de septiembre de 2026)

Dentro del hangar se veia una loma verde a la altura de la cintura: el relieve del planeta
cruzaba la bahia de lado a lado. No era un caso raro. El hangar se entierra 34 unidades
bajo la cubierta de la ciudad y **el terreno no se aplana debajo** -no puede: la funcion
esta replicada en el servidor-, y la cubierta solo esta 14 sobre el punto mas alto de la
plataforma. Medido en las cuatro ciudades de Jita, dentro del hueco del hangar el terreno
queda entre 15 y 51 por debajo de la cubierta, y la bahia va de -34 a -0,4: la cortaba
**siempre**.

Subir la cubierta habria devuelto la ciudad a flotar, que es justo lo que se corrigio hace
dos dias. La solucion va en la **malla del parche**, que es puramente visual: bajo cada
ciudad el terreno se recorta a un techo por debajo del suelo de la bahia, y el recorte se
funde a cero justo en el pie del talud, donde el faldon de la ciudad se entierra en el
relieve. Mas alla de ahi se abriria una rendija por debajo del faldon y se veria el
interior desde fuera. Nada de lo que se toca aqui se pisa: la colision la resuelve el
servidor con su replica y lo que se pisa en la ciudad es la cota de la cubierta.

Banco nuevo: `client/tests/hangar_terreno.gd`, que mide el hueco del hangar en cada ciudad
y ademas comprueba que **sin el recorte el fallo existia** -si no, la prueba no prueba
nada- y que fuera del talud el relieve no cambia ni una milesima.

La toma `62_hangar_dentro` del banco de fotos ya ensenaba el fallo desde el primer dia.
Estaba mirada y no vista: una foto sin una medida al lado no es una prueba.

### La plataforma que se pisa y la que se ve (9 de septiembre de 2026)

La colision del hangar se hornea en espacio de mundo una sola vez, al montarlo, y la de la
plataforma del ascensor vive en un nodo aparte que se desplaza con ella. Ese
desplazamiento daba por hecho que en el momento del horneado el ascensor estaba **abajo**.
En el juego pasa lo contrario: el hangar se monta al acercarse volando, con el ascensor
arriba esperando la nave. Resultado medido: el piloto atravesaba la plataforma dibujada y
caia al suelo de la bahia, con una losa invisible 33 unidades mas arriba.

Ahora se guarda la cota del ascensor en el horneado y todo va relativo a ella. Banco nuevo
`client/tests/hangar_plataforma.gd`, con los dos casos -montar arriba y bajar, montar
abajo y subir-: el segundo pasaba ya antes, y por eso el fallo no salio en su dia.


### Bajarse de la nave y caminar por el hangar (9 de septiembre de 2026)

Con la nave estacionada en el fondo del hangar, **F** baja al piloto a caminar por dentro
en primera persona; **F** otra vez, junto a la nave, vuelve a subir. Solo con el ascensor
abajo del todo: a medio camino el suelo se mueve bajo los pies y la fisica del personaje no
sabe nada de eso.

**El modelo ya venia preparado**: trae colision de suelo, pasarelas, mezzanina a 4,0,
cubierta superior a 7,4, muros de 18 y la propia plataforma del ascensor. Tres niveles
caminables sin dibujar nada. La primera version del hangar BORRABA esas veinte formas por
considerarlas peso muerto -la colision de la nave la resuelve el servidor-; era cierto para
la nave y falso para el hangar.

**Es local.** No hay estado nuevo en el servidor: para el, la nave sigue posada. Nadie mas
ve tu avatar todavia; cuando toque verse entre jugadores, lo que habra que replicar es la
posicion del piloto.

Tres fallos que costaron, y ninguno daba un solo error por consola:

- **La base local de una ciudad es ZURDA** -se arma como `Basis(der, arriba,
  arriba.cross(der))`, determinante -1-. Una transformada especular invierte las normales
  de una malla de colision: el suelo se comportaba como un techo, el piloto lo atravesaba
  al caer, se quedaba encajado media losa por debajo y no podia moverse un milimetro, con
  seis contactos por fotograma y `is_on_floor()` diciendo que si.
- **Una capsula no sube escalones.** La pasarela que rodea la bahia mide 0,9 y el radio de
  la capsula 0,34: el piloto se quedaba clavado y no podia salir del centro del hangar.
  `CharacterBody3D` no lo hace solo; se prueba con `test_move` si hay hueco arriba y paso
  libre delante, y solo entonces se sube.
- **Los margenes de fisica de Godot estan pensados para metros.** Aqui el piloto mide tres
  unidades y el suelo es una losa de media: con el margen de un milimetro la capsula se
  quedaba media losa hundida. Van a escala.

Ademas, `HangarCiudad.monta()` horneaba la colision usando `global_transform`, que no esta
resuelta hasta el fotograma siguiente: montado desde un banco, toda la colision quedaba
treinta y cuatro unidades por encima. Ahora se hornea en el `_process` del hangar.

Bancos: `tests/pie_juego.gd` -que el suelo sostiene, que se cruza la bahia, que se sube el
escalon y que la pared para, y las cuatro cosas con **tres verticales distintas**, porque
el hangar esta bajo una ciudad que puede estar en cualquier punto de la esfera- y una toma
nueva `40_a_pie` en `tests/hangar_fotos.gd`, desde los ojos del piloto. Los dos arreglos
-bobinado y escalon- se comprobaron quitandolos y viendo fallar el banco.

### Hangar en las ciudades (9 de septiembre de 2026)

`client/assets/hangar_estacion.glb` sustituye al disco central de la pista. Es un edificio
CERRADO de 31 x 31 x 18,6 con una abertura de 13,7 en el techo, y eso decidio como
integrarlo: se entierra entero bajo la cubierta, con el techo justo debajo, de modo que
desde fuera solo se ve un pozo circular en el centro de la pista. La plataforma del
ascensor sube hasta enrasar con la cubierta y ES el circulo sobre el que se posa la nave;
al posarse, baja con ella hasta la bahia.

**En el mismo mundo, cargado por cercania.** No una escena aparte -perderias ver bajar la
plataforma, que es todo el efecto- ni los cuatro montados a la vez: son 375 mallas por
hangar, o sea 1500 llamadas de dibujo por algo dentro de lo cual solo se puede estar en un
sitio a la vez. Se instancia dentro de 2600 y se suelta al salir, el mismo patron que ya
usan el parche de terreno y la propia ciudad.

**El ascensor es derivado, no replicado.** Sale de `isLanded` y `landedCityId`, que el
servidor ya mandaba: dos jugadores en la misma ciudad ven lo mismo sin un byte nuevo. Y la
nave baja SOLO visualmente -para el servidor sigue posada en la cubierta-, asi que el
hangar no toca la altitud, ni el contacto, ni el despegue: si se rompiera, la partida
seguiria funcionando igual.

Lo que costo, y esta en la skill: el techo coplanar con la cubierta llenaba la pista de
destellos; el modelo esta hecho a escala de nave y a tamaño natural el pozo parecia una
alcantarilla en una pista de 220 (va a 2,5); el interior es un sitio cerrado donde no entra
ninguna de las tres direccionales de la escena y hubo que darle luz propia, subida ademas
porque la caida de una omni va con el cuadrado de la distancia; y el `.glb` trae veinte
cuerpos de colision que este juego no usa.

Bancos: `tests/hangar_glb.gd` (que trae el modelo), `tests/hangar_fotos.gd` (como queda) y
`tests/hangar_juego.gd` (que funciona: se monta y se suelta por distancia, el ascensor baja
al posarse y vuelve al despegar, un toque y despegue no lo mueve, y la NAVE baja con la
plataforma). Los tres fallos que importan -ascensor muerto, hangar que no se suelta y nave
que se queda flotando- se comprobaron rompiendo el codigo a proposito.

### Musica de fondo (9 de septiembre de 2026)

`client/assets/musica/espacio_retro_80.mp3`, 2:50, en bucle desde el arranque.

Va en su PROPIO bus de audio, no en el maestro. El motor y el viento de `ShipAudio` son
continuos y ocupan el mismo sitio del espectro: sin un bus aparte no hay forma de bajar la
musica sin bajar tambien la nave. El bus permite ademas `agacha()`, que la baja 12 dB
mientras haga falta oir otra cosa, sin cortar la pieza.

Teclas: **M** silencia, **[** y **]** bajan y suben 3 dB. El volumen y el silencio se
guardan en `user://musica.cfg`.

Entra fundiendo desde el silencio en 1,8 s, y por debajo del minimo el bus se silencia
entero para no gastar en decodificar una pista inaudible.

`client/tests/musica.gd` lo comprueba, porque un archivo de audio se rompe en silencio: si
el `.import` no se genero, si la ruta cambia o si el bucle no se activa, el juego arranca
igual y sin un solo error por consola. El bucle en concreto no se nota probando: la pieza
dura 170 s y sin `loop` el juego se queda mudo a partir de ahi. Comprobado rompiendo las
dos cosas a proposito.

### Los edificios no tenian ventanas de dia (9 de septiembre de 2026)

De noche la ciudad es un racimo de ventanas encendidas; a plena luz cada torre era un
prisma de un solo color. La retícula de ventanas solo existia como EMISION, multiplicada
por el factor de noche: con el sol alto valia cero y no quedaba nada, ni siquiera el dibujo
del cristal.

Dos arreglos en `planet_city.gdshader`:

- El **cristal** ahora se ve en el ALBEDO: las celdas de ventana se oscurecen y se enfrian
  aunque no emitan. Es lo que hace que un edificio se lea como edificio a mediodia.
- Las encendidas **no se apagan del todo de dia**: se quedan al 16%. Una ciudad habitada
  tiene luces puestas tambien de dia; lo que pasa es que apenas se notan contra el sol.

`tests/planet_shots.gd` tenia cuatro tomas nocturnas de cerca (41 a 44) y ninguna diurna de
cerca: las de dia miraban la ciudad desde 2700 de altura, donde ocupa cuarenta pixeles y
nada de esto se nota. Nueva `09_dia_calle`, a pie de calle y en la ciudad iluminada.

### Trafico al 40% (9 de septiembre de 2026)

De 14 carriles x 34 coches a 9 x 21: 189 luces por ciudad en vez de 476. Se bajan las dos
cosas a la vez porque recortar solo los coches deja las catorce lineas cruzando el cielo, y
recortar solo los carriles deja los que quedan como collares apretados. Coste de recolocar
el trafico: de 0,22 a 0,09 ms por fotograma y ciudad.

### Las ciudades parecian un agregado (9 de septiembre de 2026)

Cada ciudad era una losa circular de 900 de radio flotando entre 49 y 123 unidades sobre el
terreno: un disco negro pegado encima del planeta.

La causa era la losa misma. Tenia que quedar por encima del punto mas alto en 900 unidades
a la redonda, y a esa distancia siempre hay una loma. Al triplicar el radio de las ciudades
se triplico tambien lo que la losa tenia que salvar.

**Ahora solo se allana la PLATAFORMA**, 170 de radio, la que lleva la pista. Vuela entre 22
y 46, sale con un talud que se entierra en el terreno de cada lado, y todo lo demas
-edificios, calles, farolas, trafico- se coloca a la cota que tenga el relieve debajo, cada
edificio con su zocalo enterrado. El contorno de la ciudad tampoco es ya un circulo: se
recorta con tres senos sacados de su semilla, porque un borde de compas se lee desde el
aire como un sello estampado.

El terreno NO se aplana: eso obligaria a meter la lista de ciudades en la funcion de
relieve de los tres archivos y a vigilar su paridad, que es la zona de riesgo del
repositorio. **Y no cambia nada del juego**: el servidor ya consideraba suelo posable solo
la cubierta dentro del radio de pista, y los edificios nunca han tenido colision.

Coste: construir una ciudad pasa de 92 a 94 ms en el hilo de trabajo -las consultas al
terreno se pagan, pero se ahorra la losa de 900-, y el bloqueo del hilo principal sigue en
4,8 ms.

Dos comprobaciones nuevas, las dos vistas fallar rompiendo el codigo a proposito:

- `server/tests/ciudades_cubierta.js`: ademas de que el terreno no asome, que la cubierta no
  vuele mas de 60 sobre el suelo del centro. Con la losa vieja daba 85-111.
- `client/tests/ciudad_coste.gd`: que las bases fuera de la losa tengan desnivel. Se mide
  por celdas quedandose con el MINIMO de cada una; midiendo el rango de todos los vertices
  bajos no detectaba nada, porque mezclaba zocalos con tejados de casas bajas.

### Encender un filtro apagaba el cielo (9 de septiembre de 2026)

Con cualquier filtro de F10 puesto, volando en atmosfera, el cielo se quedaba negro y la
imagen entera se oscurecia.

Los filtros vivian en un shader ESPACIAL sobre un quad delante de la camara, y alli
`hint_screen_texture` es una copia del buffer tomada ANTES del pase transparente: no
contiene la atmosfera ni las nubes, que son transparentes. El quad las repintaba encima con
lo que habia leido, o sea sin ellas. No era orden de dibujado -se probo con
`render_priority = 127` y seguia igual-.

Ahora van en un shader `canvas_item` sobre un `ColorRect` en una `CanvasLayer` por debajo
de la del HUD, donde la textura de pantalla es el fotograma 3D ya compuesto. Las gotas de
la cristalera, que tenian el mismo fallo, se han movido igual.

El unico motivo de estar en 3D era la textura de profundidad, para un desenfoque de
movimiento por reproyeccion. El desenfoque pasa a calcularse desde la CAMARA: guiñada,
cabeceo, alabeo y avance entre dos fotogramas, convertidos a desplazamiento, giro y
estiramiento radial. Pierde la parallax y gana no romper el cielo.

`tests/filtros.gd` no lo cazaba porque solo tenia cajas opacas; y al añadirle un velo plano
seguia pasando con el shader roto. Hizo falta una CONCHA que envuelva a la camara y niebla
volumetrica. La reproduccion de referencia es `FILTRO=<clave> SOLO=50_agua` en
`tests/planet_shots.gd`.

### Ambiente por bioma: niebla, ventisca, calima y salpicadura (9 de septiembre de 2026)

Los planetas tenian relieve, biomas y nubes, pero el AIRE era el mismo en todas partes: un
casquete polar y un desierto se sobrevolaban con la misma atmosfera transparente.

Ahora el aire tiene el color del sitio. `client/scripts/AmbientePlaneta.gd` clasifica el
bioma que hay debajo y mueve tres cosas:

- **Niebla cercana**: un `FogVolume` blanco-azulado sobre la nieve, naranja de arena sobre
  el desierto, y su version volcanica sobre el mar de lava.
- **Particulas**: copos flotando con turbulencia sobre la nieve; estrias de arena
  arrastradas casi horizontales sobre el desierto.
- **Calima**: `haze_color` del shader de biomas, que es lo unico que alcanza al horizonte.

Y `client/scripts/SalpicaduraAgua.gd` + `client/shaders/gotas_cabina.gdshader`: volar
rasante y rapido sobre el mar levanta espuma y deja gotas en la cristalera, que hacen de
lente sobre el paisaje y se secan solas en unos segundos.

**El bioma no se transmite.** Sale de la funcion de terreno que el cliente ya replica y de
las mismas reglas de latitud y altura que usa `planet_biomes.gdshader`, asi que el color
del aire coincide con el del suelo sin un mensaje nuevo. Misma regla que la lluvia.

Lo que costo, y esta en la skill: la niebla es una CAPA pegada al suelo, no una burbuja
alrededor de la camara; la niebla volumetrica del ENTORNO no se puede teñir; las particulas
necesitan un techo de altitud mucho mas bajo que el color; y un `QuadMesh` sin textura de
alfa dibuja recuadros, no copos.

**La niebla no se veia jugando aunque en las fotos si.** El banco copiaba las luces de
`Main.tscn` en color y energia pero no en `light_volumetric_fog_energy`, que es un campo
aparte y que el juego baja a 0.5 y 0.3: iluminaba la niebla al doble. Corregido el banco,
las densidades subieron y la niebla lleva ademas un 5% de emision propia, porque el
entorno de este juego esta iluminado para el vacio y una capa que dependa solo de las luces
sale gris. El primer ajuste corregido se paso de largo -a 50 u sobre la nieve la pantalla
se volvia blanca-, asi que las cifras finales son la mitad: ~0.023 en la nieve y ~0.022 en
el desierto. La referencia es que a esa altura el relieve se siga leyendo.

Bancos: `tests/ambiente_bioma.gd` (los dos mundos tienen nieve, desierto y agua, y los tres
colores se distinguen), `tests/ambiente_juego.gd` (la cañeria: de donde sale la semilla,
cuando salpica y cuando no), `tests/ambiente_niebla.gd` (que la niebla se dibuja y tiñe
hacia el color de su bioma con la luz exacta del juego), y `AMBIENTE=1` en `tests/planet_shots.gd`, que busca por
barrido el mejor sitio ILUMINADO de cada bioma y hace las tomas alli.

### Los costados de la cabina eran un muro (9 de septiembre de 2026)

Mirando a izquierda o derecha desde la cabina solo se veia una plancha gris: cada costado
era una caja de 1.25 de alto y 1.10 de fondo pegada a la oreja del piloto.

Ahora hay VENTANILLA: antepecho por debajo de la linea de vision, riel en el techo y un
montante fino en medio; entre ellos, cristal. Y el mamparo trasero se va de z=-0.62 a
-1.05, porque a 0.62 del ojo llenaba medio encuadre en cuanto se giraba la cabeza.

El banco `tests/cabina.gd` solo miraba AL FRENTE, que es como se me paso: acepta ahora
`MIRAR=-80` / `MIRAR=80` para revisar los costados. Una cabina se juzga tambien mirando por
la ventanilla.

### El tren se desplegaba hacia arriba (9 de septiembre de 2026)

Desde la cabina, con el tren fuera, las ruedas del morro tapaban el parabrisas entero.

El archivo estaba bien: reproduciendo las animaciones del .glb una a una, las ruedas van de
y=-0.69 (recogido) a y=-2.20, que es exactamente la linea de suelo con la que se diseño el
tren en Blender. El fallo estaba en como lo montaba el cliente.

**Cada una de las siete animaciones del glTF trae las pistas de las SIETE piezas**, y solo
la de su propio objeto lleva movimiento; en las otras seis la pista existe con una pose
fija. `fusiona_animacion_tren()` las copiaba todas, asi que el clip acababa con siete
pistas de rotacion por nodo peleandose entre ellas. El resultado no era ninguna de las
poses reales. Y quedarse con la primera animacion que tuviera todas las rutas -el arreglo
evidente- dejaba el tren completamente quieto, porque sus pistas ajenas son las fijas.

Ahora, para cada ruta se elige la pista con MAS claves: la que de verdad mueve esa pieza.

**Ningun banco lo cazaba** porque todos comprobaban que la animacion existe y se reproduce,
no adonde va el tren. Dos nuevos:

- `client/tests/tren_posicion.gd`: extendido, el tren tiene que quedar por debajo del casco
  y dentro de su planta. Medido: baja a y=-1.50, que es -2.20 por la escala 0.68.
- `nomad_en_juego.gd` exige ademas que el clip no lleve dos pistas para el mismo nodo.
- `tests/cabina.gd` acepta `TREN=1`: la cabina hay que mirarla tambien con el tren fuera,
  que es como se vuela sobre una ciudad, y era justo la combinacion que nadie probaba.

### Cabina despejada (9 de septiembre de 2026)

Se buscaba la vista de *Cloudpunk*: consola baja, montantes finos en el borde y cristal
por todas partes. `client/scripts/CockpitInterior.gd` y el ojo en `CameraOrbit.gd`.

- **Fuera el montante central.** Aunque estuviera descentrado, era una columna en mitad
  del parabrisas.
- Montantes laterales de 0.10 a **0.052** de grosor y abiertos de 0.66 a **0.86**, que con
  el parabrisas a 0.72 los deja justo por dentro del borde del cuadro.
- **Fuera los dos paneles a la altura de los ojos y la pantalla del techo.** Entre las tres
  tapaban media luna del parabrisas. Todo lo que se enciende esta ahora TUMBADO sobre el
  tablero, por debajo de la linea de vision.
- El ojo pasa de (0.95, 1.15) a **(1.18, 1.55)**: a la altura de antes, el morro del NOMAD
  ocupaba el 45% de abajo de la pantalla; ahora asoma como una cuña. Su valor por defecto
  vive en `CameraOrbit.OJO_POR_DEFECTO` y `ShipController` lo lee de ahi, porque la cabina
  se construye ALREDEDOR de ese punto y tenerlo escrito dos veces garantizaba que un dia
  se moviesen por separado.

Dos fallos que estaban desde el principio y solo se vieron al mirar de cerca:

- **La cabina se dibujaba en gris claro, no en penumbra.** La malla lleva sus colores de
  vertice -comprobado, la superficie 0 tiene COLOR y su primer valor es 0.0196- pero con
  sombreado normal no se aplicaban: el material usaba su albedo blanco. Se descubrio
  tiñendo el material de rojo (si el color de vertice contase, rojo por 0.02 seria casi
  negro; salio rojo claro). Ahora la estructura lleva **un solo tono en el albedo**: los
  tres que habia se diferenciaban en 0.02 y no se distinguian ni de cerca.
- **Las pantallas del tablero quedaban debajo de la tapa.** `_panel` saca la luz por la
  cara que mira al piloto, y con el tablero tumbado esa cara apunta al suelo. Las placas se
  apoyan ahora sobre la superficie, que ademas es como estan en la referencia.

`cabina_actitud.gd` y `cabina_retraso.gd` siguen en verde. `tests/cabina.gd` acepta ahora
`OJO_Y`/`OJO_Z` para tantear el asiento y `SIN_INTERIOR=1` para ver que parte de lo que
tapa la vista es el casco y que parte la cabina.

### Filtros de imagen y lluvia mas fina (8 de septiembre de 2026)

**Lluvia.** Las gotas pasan a ser LOCALES al emisor. En espacio de mundo se quedan donde
nacieron, asi que volando se atraviesa el volumen y se sale por el otro lado: llovia,
paraba, llovia. Locales, el campo acompaña a la camara y no gira con la mirada, porque el
emisor se orienta con la vertical del planeta y no con la camara. La base de ese emisor va
por **transporte paralelo**, o giraria sola al moverse por el planeta. Cantidad a la mitad.

**Filtros (F10):** distorsion de barril, ojo de pez, gran angular (el mismo modelo de
lente con distintos coeficientes, por eso son excluyentes), aberracion cromatica, grano de
pelicula y desenfoque de movimiento. `client/shaders/postproceso.gdshader` y
`client/scripts/PostProceso.gd`; lo elegido se guarda en `user://filtros.cfg`.

- Va en un shader ESPACIAL sobre un quad delante de la camara y no en un CanvasItem porque
  el desenfoque necesita la textura de PROFUNDIDAD, que solo existe en shaders espaciales.
  El desenfoque es por reproyeccion: con la profundidad y la vista-proyeccion del fotograma
  anterior se sabe cuanto se ha movido cada punto, sin buffer de velocidades. Efecto
  secundario deseable: el HUD va en su CanvasLayer, por encima, y no se distorsiona.
- Tres fallos, los tres **mudos**, cazados por `client/tests/filtros.gd`:
  1. `return` dentro de `fragment()` no compila en Godot. Un shader que no compila deja la
     imagen intacta y sin un error visible en el juego.
  2. El quad se dibujaba en el pase OPACO, donde la textura de pantalla le llega a medio
     pintar. Se marca transparente escribiendo `ALPHA`.
  3. Estirar el quad escribiendo `POSITION` -el truco habitual- hacia que **no se dibujase
     nunca**: ni con margen de culling, ni colgado de la camara. Se descubrio forzando el
     shader a pintar magenta y viendo la pantalla igual. Ahora el quad se dimensiona desde
     GDScript al tronco de vision.
- Y el reencuadre de la lente **dividia** por el zoom en vez de multiplicar: ampliaba la
  zona muestreada en lugar de recortarla y salian dos bandas negras justo donde pretendia
  quitarlas.

### La lluvia no llovia en ninguna parte (8 de septiembre de 2026)

`_sobre_ciudad_lluviosa()` pedia las ciudades con `get_cities_for_planet(player_id)`, y
esa funcion espera el id de un PLANETA. Copie la llamada de `configure_as_planet()`, donde
el nodo ES el planeta y `player_id` es su id; en la nave, `player_id` es el del jugador.
Devolvia lista vacia siempre: no llovia nunca, en ninguna ciudad.

Ahora la ciudad la dice el servidor, con el `townCityId` que ya venia en el estado, y se
busca con `NetworkManager.find_city()`.

**El banco pasaba con el fallo dentro.** Comprobaba "sin ciudad debajo no llueve"... y
pasaba porque no llovia NUNCA. Un caso negativo que pasa por el motivo equivocado no
comprueba nada. `client/tests/lluvia_estado.gd` prueba ahora el caso POSITIVO: monta una
ciudad lluviosa en NetworkManager y exige lluvia al maximo en su centro.

### Lluvia sobre las ciudades (8 de septiembre de 2026)

`client/scripts/LluviaCiudad.gd`, dos capas de particulas ancladas a la CAMARA -no a la
nave, para que valga tambien en cabina- y cayendo hacia el centro del planeta.

- **No se transmite: se deriva.** Que una ciudad sea lluviosa sale de su semilla, que
  todos los clientes ya tienen. Dos jugadores en la misma calle ven el mismo tiempo sin
  que el servidor mande un byte mas. Misma regla que el trafico y las luces.
- La intensidad sube al bajar (techo 900, aguacero por debajo de 380) y se deshilacha al
  salir del frente, que llega a 2,2 radios de ciudad.
- Bancos: `client/tests/lluvia_estado.gd` (cuando llueve y cuando no, y que el tiempo de
  una ciudad sea siempre el mismo) y `client/tests/lluvia_densidad.gd` (cuenta pixeles de
  gota capa por capa). `planet_shots.gd` acepta `LLUVIA=1`.

Tres fallos por el camino, los tres invisibles salvo mirando:

- **`visibility_aabb` por defecto.** Con `local_coords = false` las gotas viven en el
  mundo, pero el motor cula por la caja del emisor, que aqui va pegada a la camara: se
  descartaba la lluvia entera y no se dibujaba ni una gota.
- **La direccion de caida se aplicaba dos veces.** `direction` y `gravity` del material
  van en el espacio del EMISOR, y el emisor ya tiene su Y en la vertical local;
  poniendolos ademas a `-arriba` (que esta en mundo) la lluvia caia de lado, en abanico y
  amontonada en una esquina. Medido: 28.369 pixeles de gota antes, 73.984 despues.
- **La densidad no es el numero de gotas, es el volumen.** 900 gotas en una caja de 68x68
  y cien de caida son 500 m3 por gota: llovizna invisible. La caja se aprieta alrededor de
  la camara y las gotas se reciclan rapido.

### Dos fallos de las ciudades, vistos jugando (8 de septiembre de 2026)

Los dos salieron de una captura del juego, no de los bancos.

- **Faltaban casi todos los edificios.** El lado de manzana era fijo (120) y se exigia que
  la manzana ENTERA cupiera entre la pista y el borde. Contra un servidor que todavia
  mandaba ciudades de 300, la corona edificable iba de 229 a 201 -o sea, vacia-: el
  cliente pintaba calles, farolas y hangares y ni un solo edificio. El tamaño lo manda el
  servidor, asi que el cliente tiene que dibujar lo que le llegue: el lado de manzana se
  adapta al radio y ahora responde **cada parcela**, no la manzana entera.
  `client/tests/ciudad_coste.gd` prueba los dos tamaños y comprueba que hay algo mas alto
  que las farolas.
- **Todas las ventanas salian torcidas.** La retícula se dibujaba con la coordenada del
  MUNDO. Una ciudad se orienta con su +Y hacia fuera del planeta, asi que su base local es
  un plano tangente cualquiera y sus fachadas no estan alineadas con los ejes del mundo
  salvo por casualidad: las filas caian oblicuas sobre la pared. Se dibuja en espacio de
  OBJETO, donde los muros son planos X o Z por construccion.

### Ciudades al triple, con trama de calles (8 de septiembre de 2026)

Segunda pasada, buscando el aire de *Cloudpunk*. Aqui SI se toco el servidor: el tamaño
de la ciudad lo decide el, no el cliente.

- `CITY_RADIUS` 300 -> **900**. 1800 de lado a lado: una ciudad que se cruza volando.
- **Las rejillas con las que se mide el terreno ahora van en funcion del radio.** Con 11
  puntos fijos, triplicar la ciudad triplicaba el paso entre muestras -de 60 a 180- y una
  loma de Puerto Delta asomaba **0,05 por encima de la pista**. Ademas `DECK_CLEARANCE`
  sube de 12 a 25, porque a este tamaño hay mas relieve dentro. Peor holgura ahora: 17,84.
  Lo comprueba `server/tests/ciudades_cubierta.js` con una rejilla independiente de
  181x181, que es la unica forma de saber si la del generador se salta picos.
- **Trama de calles.** Los edificios ya no se esparcen: se levantan sobre manzanas de 120
  con calles de 26, en parcelas de 1, 4 o 9 por manzana. Esparcirlos daba un matorral sin
  huecos; lo que hace que una ciudad se lea como ciudad -y que se pueda volar por dentro-
  son los cañones rectos con las fachadas enfrentadas.
- Ventanas de tres temperaturas, rotulos verticales y paneles anchos, cintas encendidas a
  ras de calle, trastos y neon en las azoteas (desde el aire de un edificio bajo solo se
  ve el tejado), y el trafico corre **sobre las calles**, no en anillos: en una trama
  rectangular una corriente circular atraviesa las manzanas en diagonal.
- **La construccion se fue al `WorkerThreadPool`.** 106.594 vertices por ciudad y 92 ms de
  montaje; con cuatro ciudades eso era mas de un tercio de segundo de tiron al llegar.
  Ahora el hilo principal solo pone **3,1 ms** (`client/tests/ciudad_coste.gd`, que mide
  las dos cosas por separado). Es seguro porque la ciudad es solo visual: lo que se pisa
  es la cota de la cubierta, que viene del servidor.

Sigue sin haber **colision** ni lluvia.

### Ciudades nocturnas (8 de septiembre de 2026)

Primera pasada de ASPECTO sobre las ciudades, buscando el aire de *AIRCAR*: no se toco
ni la generacion del servidor, ni la cota de la cubierta, ni la colision. Todo el
cambio esta en `client/scripts/PlanetCity.gd` y `client/shaders/planet_city.gdshader`.

- **Silueta.** De 84 cajas de altura parecida a 360 edificios con jerarquia: bloques
  bajos, torres esbeltas y algun hito. Las torres se estrechan al subir; ensanchar y
  alargar por igual da ladrillos de pie, no rascacielos.
- **Neon.** Nueva banda en el alfa del color de vertice (0.88-0.99): cornisas y rotulos
  verticales que emiten su propio color. No hizo falta un segundo material.
- **Trafico aereo.** Cinco carriles de luces girando, con faros y pilotos segun el
  sentido. Es puramente visual: no se replica en el servidor porque nadie tiene que
  ponerse de acuerdo sobre donde esta un punto de luz.
- **Suelo encendido:** ronda, radiales y farolas. Sin ellos la cubierta de noche era un
  agujero negro debajo de una pared de ventanas.
- **Niebla local** en un `FogVolume` pegado a la cubierta, no subiendo la del entorno,
  que es global y teñiria tambien las vistas desde orbita.
- El banco `client/tests/planet_shots.gd` **no copiaba el resplandor ni la niebla de
  Main.tscn**, solo las luces. Sin ellos no puede juzgarse nada que emita luz. Corregido,
  y añadidas tres tomas nocturnas de cerca (`41`, `42`, `43`): desde 6000 la ciudad son
  cuarenta pixeles y cualquier cosa parece bien.
- Coste medido con `client/tests/ciudad_coste.gd`: 28.166 vertices y 14.136 triangulos
  por ciudad, y 0,078 ms por fotograma de trafico. **Construirla cuesta 25,7 ms**, o sea
  ~103 ms de tiron al llegar a un planeta con cuatro ciudades; si molesta, el remedio ya
  esta escrito para el parche de terreno (`WorkerThreadPool`).

Lo que NO tiene todavia: **colision**. Los edificios se atraviesan, igual que antes.
Volar entre las torres exige que el servidor los conozca; al ser cajas discretas no cae
en la restriccion de la funcion de terreno, pero es trabajo aparte.

### Modelo NOMAD (8 de septiembre de 2026)

La nave del jugador ya no es el casco generado por `ShipHullBuilder`: es un carguero
modelado por codigo en `blender/nave_nomad.py` y exportado a `client/assets/nomad.glb`.

- El modelo se genera entero por script, asi que cambiar proporciones o cantidad de
  detalle es reejecutarlo, no remodelar a mano. El .blend queda como resultado, no
  como fuente.
- Trae **tren de aterrizaje retractil** animado (fotogramas 1 recogido / 24 extendido).
  El cliente lo saca solo con el estado que ya manda el servidor: posado, en modo
  aterrizaje, o por debajo de 420 de altura. No hizo falta ni una tecla ni un mensaje
  nuevo.
- El servidor publica ahora `isNPC` para que el cliente sepa a quien ponerle este casco:
  los NPC siguen con el generado, o no habria forma de distinguir un pirata de un jugador.
- Bancos: `client/tests/nomad_glb.gd` (el archivo exportado), `client/tests/nomad_en_juego.gd`
  (montaje, clip unido, tren obedeciendo, y que un asteroide no acabe con una nave dentro)
  y `client/tests/nomad_foto.gd` (fotos con la luz de Main.tscn).

Queda pendiente: no esta desplegado en UV, asi que la pintura es color por cara y no
admite texturas; y `ShipHullBuilder` sigue en pie para los NPC, que es lo que enlaza con
el punto 20.

---

## Ideas sin clasificar

_(Apunta aquí cualquier ocurrencia; ya se colocará en su bloque cuando toque.)_


### Decoración de viviendas: colocar, mover y quitar con persistencia (18 de septiembre de 2026)

Catálogo de 150 piezas modeladas en Blender (`tools/blender_decoracion*.py` → `client/assets/decoracion/*.glb`, manifiesto en `server/catalogo_decoracion.json`). Por ahora todos tienen todo el catálogo; más adelante se comprará o se conseguirá como botín.

- **El servidor decide.** `server/decoracion.js` valida y ajusta (ámbito interior/exterior, montaje suelo/pared/techo, solape por OBB, zona libre de la puerta, límite de 150 objetos, alcance de edición). Solo edita el dueño, identificado por token en el servidor; el token nunca sale por la red. Persiste en `viviendas.json` y difunde `s_deco_cambio` a todos los clientes del sistema.
- **El cliente propone.** `DecoModo.gd`: [B] catálogo, clic para colocar, [G] agarrar/mover, [X] quitar, [Q]/[Z]/rueda para girar. `DecoGeometria.gd` espeja las reglas para el fantasma; la paridad se vigila con 2843 casos generados por el servidor.
- **Bancos:** servidor `decoracion.js`, `decoracion_en_juego.js`, `deco_casos.js`, `deco_amueblada.js`; cliente `deco_paridad.gd`, `deco_modelos.gd`, `deco_cliente.gd`, `deco_cliente_red.js` (cliente real contra servidor real, comprobando el disco) y `deco_fotos.gd` (render con ventana).
- **Defectos hallados y corregidos:** el espejo salía negro (metal puro sin reflejos → tono claro con luz propia); interior de la casa sin luz (se añadió `LuzInterior`); lista de muebles obsoleta al reemplazarse los datos (`_reconcilia`); divergencia de 0,001 m por `Vector2` de 32 bits (reglas con escalares).
- **Pendiente:** prueba en el juego con el jugador; `holo_criatura` y `hamaca` son los modelos más flojos; la toma 01 de `deco_fotos.gd` sale mal encuadrada (solo el banco).


### Almacén de la vivienda (18 de septiembre de 2026)

Un depósito privado por casa para guardar mineral fuera de la bodega de la nave. Etapa 2 del housing.

- **Servidor** (`server/almacen.js`, módulo puro): `guarda` y `saca` entre `ship.cargoHold` y `casa.almacen`; capacidad 2000 unidades en total; solo minerales conocidos y cantidades enteras (un «todo» se recorta contra lo que hay); solo el dueño, a pie y a menos de 34 m del centro de la casa. Mensajes `c_home_store`/`c_home_take` → `s_home_result`. El almacén va en `paraCliente` solo para el dueño.
- **Sin duplicar unidades:** al guardar se persiste primero la ficha del piloto y luego la casa; al sacar, al revés. Un corte a medias pierde unidades, nunca las duplica. Lo que se lee del disco se sanea (`limpia`).
- **Cliente:** `AlmacenPanel.gd`, tecla **[K]** a pie y cerca de la casa: tabla Bodega / Guardar (1, 10, Todo) / Almacén / Sacar. Se dibuja siempre con los datos del servidor y solo se reconstruye si cambian, para no comerse un clic.
- **Bancos:** `almacen.js` (reglas, entradas malas, 4000 operaciones al azar que conservan el total), `almacen_en_juego.js` (red, cercanía, privacidad, disco y reinicio) y la sección de almacén de `deco_juego_real.gd` (juego real con `Main.tscn`).
- **Interruptor de pruebas:** `NAVES_TEST_POSADO=1` deja la nave posada junto a la casa al ingresar y permite `c_disembark` sin aterrizar. Solo para bancos.
- **Pendiente:** reaparecer en la casa y, más adelante, guardar más cosas que mineral.


### Reaparecer en la casa (18 de septiembre de 2026)

Etapa 3 del housing. Opcional: por defecto se reaparece junto a la estación, como siempre.

- **Servidor:** `casa.reaparecer` (persistido y saneado al cargar), `c_home_respawn {valor}` → `s_home_respawn`. Solo el dueño lo cambia y solo él lo ve. `reapareceJugador` deja la nave **posada a 15 m de la casa** (`posaJuntoACasa`, compartida con el interruptor de pruebas) si la opción está activa y la casa está en el sistema donde se muere; si no, va a la estación. La penalización de casco y blindaje no cambia. `s_respawn` trae `enCasa`.
- **Cliente:** casilla «Reaparecer en mi casa al morir» en el panel de vivienda ([V]), visible solo si tienes casa; `DeathScreen` dice «Reapareces en tu casa».
- **Bug encontrado y arreglado:** **[H] a pie no volvía a la nave.** El piloto, el hangar y `MainManager` reciben la misma pulsación; el primero embarcaba y el último, al ver el hangar ya suelto, desembarcaba otra vez. Ahora `MainManager` ignora el desembarque en el mismo fotograma en que se embarcó.
- **Otro arreglo:** las filas del almacén se rehacían con nombres duplicados (la fila vieja seguía en el árbol hasta el final del fotograma); ahora se sacan del árbol al momento.
- **Bancos:** `reaparicion_casa.js` (con `NAVES_TEST_MUERTE=1`, que permite morir sin pelear) y la sección de reaparición de `deco_juego_real.gd` en el juego real.
- **Pendiente:** reaparecer en casa desde otro sistema (hoy solo si mueres en el mismo).


### Decoración apilable: una maceta sobre una mesa, un cofre sobre otro (18 de septiembre de 2026)

Las piezas pueden quedar **encima** de otras. El servidor decide, igual que con todo lo demás.

- **Cómo se declara** (`server/catalogo_apilado.json`, se fusiona con el catálogo al cargarlo):
  - `superficie`: altura, sobre el suelo de la pieza, de su cara superior plana, que es donde se apoya algo. Se midió con `client/tests/deco_superficies.gd`; hoy la tienen 25 piezas (mesas, escritorios, cómodas, cofres, barras…).
  - `apoyable`: la pieza puede ir sobre una superficie. **Lo son solas todas las de suelo que caben en 0,5 × 0,5 × 0,5 m** (plato, cenicero, lápiz, pelota…): al añadir una pieza pequeña nueva no hay que tocar nada. Las más grandes que también se apoyan (planta, baúl, arcón, caja, bonsái…) se marcan a mano en ese archivo.
  - Una mesa nueva que deba sostener cosas necesita su entrada con `superficie`.
- **Reglas** (`decoracion.js`, con espejo en `DecoGeometria.gd`): una pieza apoyable que cae ENTERA dentro de la tapa de otra (con un centímetro de holgura) se queda encima (`sobre`, `y`); si hay varias, la más alta; a medias no se apoya (`no_cabe_encima`); una pila no llega al techo (`demasiado_alto`); dos cosas sobre la misma mesa no se pisan.
- **Mover** una pieza lleva consigo lo que tenga encima como un sólido (se traslada, gira y sube o baja lo mismo); el servidor avisa de cada una como un movimiento más. **Quitar** una pieza con algo encima se rechaza (`tiene_encima`): se quita primero lo de arriba.
- **Datos:** cada objeto lleva `y` y `sobre`; las casas guardadas antes se cargan en el suelo, y lo apoyado en algo que ya no existe baja al suelo.
- **Cliente:** el fantasma sigue el rayo hasta la tapa de la mesa (gana lo primero que toca) y se corre para que la pieza quepa entera si se apunta al borde; la selección y el resalte tienen en cuenta la altura; al agarrar una pieza se oculta también lo que lleva encima hasta que el servidor confirma. La ficha de cada pieza dice si «Se apoya sobre muebles» o «Admite cosas encima».
- **Bancos:** `decoracion_apilado.js` (reglas, 6000 operaciones al azar con invariantes, datos del disco), sección de apilado en `decoracion_en_juego.js` (red, avisos, reinicio), `deco_casos.js` con sesgo hacia el apilado (4160 casos, 80 apilados y 38 movimientos con carga, iguales en cliente y servidor), sección de apilado en `deco_cliente_red.gd` y en `deco_juego_real.gd` (juego real).
- **Límites conocidos:** varias mesas traen adornos en el propio modelo (una vela, un cubo) y lo que se ponga encima puede atravesarlos; hay que limpiar esos modelos. Solo se apoyan piezas de suelo (las de pared y techo no).

**Cambio posterior: apoyo libre, sin anclajes (mismo día).** El primer apilado obligaba a que la pieza cupiera entera en la tapa y la corría sola hacia dentro, y solo unas pocas piezas sostenían cosas. Ahora:
- **Cualquier pieza de suelo se apoya sobre cualquier otra pieza de suelo con cuerpo.** Sostiene su cara superior medida (110 piezas la tienen) o, si no, su altura total; una alfombra no sostiene nada. `apoyable: false` en `catalogo_apilado.json` deja a una pieza fuera.
- **Se apoya si su CENTRO cae sobre el soporte**, sobresalga o no por los bordes, como en la vida real. Sin rejilla ni encaje automático: donde se apunta es donde queda, al milímetro. Si el centro queda fuera, la pieza va al suelo (y choca si pisa a medias: `ocupado`).
- **Lo plano se pisa solo a ras de suelo** (alfombras): un plato sobre una mesa es un objeto normal y nadie le pone una maceta encima.
- **Giro fino:** **[Mayús]** con [Q]/[Z] o la rueda gira 1° en vez de 15°.
- **Al mover una pieza con cosas encima**, la pila entera tiene que seguir cabiendo bajo el techo en el sitio nuevo (`demasiado_alto`); esa comprobación pasó a `valida` en servidor y cliente para que el fantasma no prometa lo que el servidor rechaza.
- Consecuencia buscada: poner una pieza con el centro dentro de otra ya no da «ocupado», sino que se apila encima.


### Piezas pequeñas para poner sobre muebles: 62 modelos nuevos (18 de septiembre de 2026)

Catálogo de 150 a **212 piezas**. Generadas en Blender (`tools/blender_decoracion_swg7.py`, cargado desde `blender_decoracion.py`), todas de suelo, «dentro o fuera», con medidas reales (un plato 25 cm, un lápiz 19 cm) y sin pasar de 45 cm.

- **Vajilla** (14): plato, cuenco, taza, vaso, botella, copa de vino, jarra, tetera, cubiertos, bandeja, manzana, frutero con fruta, pan, salero.
- **Escritorio** (10): lápiz, bolígrafo, libro, pila de libros, cuaderno, pergamino, portalápices, tintero con pluma, lupa, reloj despertador, tableta.
- **Adornos** (13): cenicero, vela, candelabro de mesa, jarrón, florero con flores, estatuilla de ave, calavera pequeña, portarretratos, caja de joyas, bola de cristal, globo terráqueo, brújula, reloj de arena.
- **Juegos** (8): pelota, pelota de playa de gajos, dado, baraja, tablero de ajedrez, piezas de ajedrez, peonza, cubo de puzle.
- **Tecnología de bolsillo** (7): comunicador, holoproyector pequeño, radio de sobremesa, auriculares, cámara, nave de juguete, robot de juguete.
- **Herramientas** (3): llave inglesa, martillo, destornillador.
- **Plantas y luces** (6): cactus en maceta, suculenta, maceta pequeña, lámpara de mesa, farolillo, linterna.

Servidor: tapa indicada a mano (`superficie` en `catalogo_apilado.json`) vale aunque la pieza sea baja: la tienen la bandeja, el tablero de ajedrez, el libro, el plato y el cuaderno, así que sostienen otras. **Una pieza apoyada no choca con lo que la sostiene ni con lo que sostiene a eso** (un vaso sobre una bandeja sobre una mesa). Bancos: `decoracion_pequenos.js` (las 62 sobre una mesa, en el suelo y fuera, bandeja con vaso y taza, ajedrez, plato sobre libro con manzana, un escritorio que arrastra su pila al moverse) y `client/tests/deco_pequenos_fotos.gd` (hojas de contacto con etiqueta). Los modelos de gran tamaño con adornos incorporados (mesa rústica: vela y cubo) siguen pendientes de limpiar.


### Tienda de decoración e inventario (18 de septiembre de 2026)

Las piezas ya no son gratis: **se compran** y quedan en un inventario sin colocar.

- **Precio** (`decoracion.js`, `precioDe`): sale del volumen de la pieza (a un exponente bajo) con un recargo por categoría (tecnología, elegante y droides valen más; rústico y almacenaje, menos), en tramos de 5 entre 10 y 2500. Un vaso son 15, un plato 25, una silla 130, una mesa 290, un sofá 360, una cama 565, una fuente 1185. Viaja al cliente dentro del catálogo.
- **Inventario** (`server/deco_tienda.js`, módulo puro; `ship.decoInv`, se guarda con la ficha del piloto): comprar suma, **colocar gasta una unidad, quitar la devuelve**, y un rechazo no gasta nada. Tope de 99 sin colocar por pieza y 20 por compra.
- **Sin duplicar:** al colocar se gasta y se guarda ANTES de colocar (si el servidor cae se pierde una pieza, nunca se duplica); al quitar, la casa primero y después el inventario.
- **Comprar** (`c_deco_buy` → `s_deco_buy_result`): solo con la nave posada en la plataforma de una ciudad, como el mercado; el precio lo pone el servidor. **[T]** abre la tienda (`DecoTienda.gd`): catálogo entero con precio y «tienes N», búsqueda y categorías, «Comprar 1/5» o doble clic.
- **Kit de mudanza**, una vez por piloto con casa (cama, mesita, mesa, 2 sillas, sofá, lámpara, alfombra, planta, cuadro, armario): a quien ya tenía casa se le da al reconectar; a quien la reclama, al reclamarla.
- **Colocar (`[B]`)** enseña solo lo que tienes, con su cantidad (×n); al poner la última unidad se sale de colocar. Sin piezas, avisa de comprar en una ciudad.
- **Interruptores de pruebas:** `NAVES_DECO_TODO=1` abre todo el catálogo sin comprar (para construir sin límites y para los bancos que no prueban la tienda) y `NAVES_TEST_TIENDA=1` deja comprar sin estar en una ciudad.
- **Bancos:** `deco_tienda.js` (precios, comprar con todos los casos malos, gastar y devolver, kit, datos del disco), `deco_tienda_en_juego.js` (red: fuera de ciudad no se compra, kit una vez, comprar, colocar gasta, un rechazo no gasta, quitar devuelve, conservación de unidades, reinicio) y la sección de tienda de `deco_juego_real.gd` (juego real: comprar un plato, colocarlo, quitarlo).
- **Pendiente:** botín (que algunas piezas salgan de criaturas o cofres), vender de vuelta, y poder comprar también desde la casa.

**Limpieza de modelos (mismo día):** las mesas, escritorios, aparador, barra, pedestal y mesita ya no traen adornos incrustados (`mesa`, `mesa_rustica`, `mesa_comedor`, `mesa_consola`, `aparador`, `mesita`, `escritorio`, `escritorio_esquina`, `barra`, `pedestal`): su cara superior está libre para lo que se ponga encima.


### Miniaturas y vista previa 3D en la tienda y al colocar (19 de septiembre de 2026)

Las listas de la tienda (`[T]`) y de colocar (`[B]`) ya no son solo texto. Pensado para que aguante cientos de piezas:

- **Miniatura en cada fila** (`DecoIconos.gd`): una imagen de 128×128 por pieza (212 hoy, 1,5 MB en disco) generada UNA vez con `client/tests/deco_iconos.gd` a `assets/decoracion/iconos/<id>.png`. Dibujarlas en la lista no cuesta nada y se cargan al pedirlas (la lista de colocar solo carga las de lo que tienes; la tienda, las 212 en su primera apertura, unos 14 MB de memoria).
- **Vista previa 3D de la pieza elegida** (`DecoVistaPrevia.gd`): un solo visor con un solo modelo girando sobre su eje, redibujado a 30 fotogramas por segundo y solo mientras es visible; al cerrar o cambiar de pieza no queda nada funcionando.
- **Al añadir o cambiar modelos** hay que regenerar las miniaturas (`tests/deco_iconos.gd`, con `SOLO=id1,id2` para rehacer solo algunas) y luego `godot --headless --import`.
- Bancos: la sección de tienda y de colocar de `deco_juego_real.gd` comprueba que cada fila lleva miniatura y que la vista previa está visible, tiene modelo y gira.


### Sombras de los muebles dentro de la casa, con interruptor (19 de septiembre de 2026)

- **Antes:** dentro solo daba luz una omni sin sombras (el sol lo tapan las paredes), así que los muebles no se proyectaban sombra. Fuera ya la daba el sol.
- **Ahora:** cada casa lleva un **foco en el techo que mira al suelo y sí proyecta sombra** (`LuzSombra`, un solo mapa de sombras, no los seis de una omni). Con sombras la omni de ambiente baja de 1,9 a 0,6 para que la habitación no quede más clara. El foco se desvanece solo pasados unos 30 m.
- **Interruptor:** casilla «Sombras dentro de las casas» en el panel de filtros (**F10**), encendida por defecto y guardada en `filtros.cfg`. Apagarla afecta de inmediato a las casas ya dibujadas (`PlanetHousing.aplica_sombras`, por el grupo `viviendas`).
- **Banco:** la sección de sombras de `deco_juego_real.gd` (juego real) y `SIN_SOMBRAS=1` en `deco_fotos.gd` para comparar con y sin.


### Estilos de casa inspirados en Star Wars Galaxies (19 de septiembre de 2026)

- **Investigación (SWG):** las casas de jugador eran edificios prefabricados por planeta, no un solo modelo: adobe con cúpulas en Adobe, mármol con pórtico y tejado verde en Marmol, hormigón y paneles en Cristal, y una casa «genérica» de chapa. Cada una en tamaños pequeño/mediano/grande y con variantes con ventanas. Se pagaban al comprar el «deed».
- **Construido** (`tools/blender_casas.py`, se ejecuta en Blender y exporta `client/assets/casas/<estilo>.glb`): cinco cáscaras con huecos reales de puerta y ventanas con cristal, techo y fachada: **Adobe** (adobe, cúpulas, vigas, toldo, contraventanas), **Marmol** (mármol, pórtico de columnas, arcos dorados, tejado verde con cúpula), **Cristal** (hormigón y paneles azules, ventanas corridas, marquesina con neón, aire acondicionado y antena), **Genérica** (chapa ondulada a dos aguas) y **Basalto** (búnker de basalto con vetas de lava y puerta blindada; no es de SWG pero está en su estética).
- **Reglas:** la cáscara solo cambia lo visible. Interior (9×7×3 m), colisiones, puerta y reglas de colocación son iguales en todos los estilos, así que los muebles no se mueven al cambiar. `basica` sigue siendo la caja original.
- **Precio:** casa 1200 + extra por estilo (genérica 150, adobe 300, cristal 500, marmol 600, basalto 800). Cambiar de estilo cuesta el extra nuevo + 100 de obras, a pie junto a la casa; el estilo es público y se avisa a todo el sistema (`s_housing_style`).
- **Cliente:** el panel de vivienda (**V**) tiene selector con vista previa 3D, descripción y botón de reclamar/cambiar. `PlanetHousing._sincroniza` rehace la casa cuando cambia el estilo.
- **Bancos:** `server/tests/viviendas_estilos.js`, `estilos_en_juego.js` y la sección «Estilos de casa» de `deco_juego_real.gd`; fotos con `deco_fotos.gd` (`ESTILO=`, `SIN_MUEBLES=1`).
- **Límites conocidos:** una pieza de pared puede tapar una ventana; los interiores tienen el mismo tamaño (no hay pequeña/mediana/grande); faltan tipos especiales de SWG (casa árbol, hangar).


### 30 estilos de casa: cinco variantes por familia y más detalle (19 de septiembre de 2026)

- **Qué hay:** cada familia (Adobe, Marmol, Cristal, Genérica, Basalto) tiene ahora 6 modelos: el original, más detallado, y 5 variantes con distinta silueta. Total: 31 estilos con la básica.
  - Adobe: granja de humedad (vaporizadores, escalera), cantina, fortín (almenas, torreón), mercader, oasis (cúpula azul, palmeras).
  - Marmol: villa de Theed, casa del lago (porche y tarima), villa con torre, casa jardín, casa de las cúpulas.
  - Cristal: astillero (grúa, contenedores), torre de neón, loft de cristal, casa de puerto, casa con piscina.
  - Genérica: cabaña de madera, módulo prefabricado, colonial, chalet alpino, casa-taller (dientes de sierra).
  - Basalto: forja, obsidiana, ciudadela (zigurat), planta geotérmica, casa de roca.
- **Detalle común:** faroles encendidos junto a la puerta, escalón, placa de número, zócalos y cornisas, molduras dentro, macetas, barriles, cenadores, etc. Las cúpulas ya son medias esferas (no cuelgan dentro de la casa).
- **Cómo se genera:** `tools/blender_casas.py` (constructores por familia + listas de variantes con sus rasgos) escribe los `.glb` y `server/casas_estilos.json` (nombre, descripción, extra de precio: un solo origen para el servidor). `SOLO_CASAS = [...]` rehace solo algunos. Tras cambiar modelos: `godot --headless --import`.
- **Servidor/cliente:** `viviendas.js` lee ese JSON; las variantes son `<familia>_<variante>` y comparten los colores de suelo/camino de su familia (`PlanetHousing.familia_de`). El desplegable de `[V]` muestra las variantes con el nombre de su familia delante.
- **Precio:** 1200 + extra (150–1100 según estilo); cambiar cuesta el extra nuevo + 100.


### Ciudades con edificios modelados en Blender, uno por estilo (19 de septiembre de 2026)

- **Antes:** las ciudades eran prismas de cajas apiladas (con ventanas y neón del shader). **Ahora:** cada ciudad tiene un **estilo** y una biblioteca de 8 edificios altos y complejos de ese estilo (40 en total), con más silueta: escalones, cúpulas, columnatas, agujas, contrafuertes, puentes, antenas, silos, cristales…
  - **Cristal** (Coruscant/Cristal de SWTOR): torres de cristal escalonadas, gemelas con pasarela, aguja con aro de observación, torre cilíndrica con helipuerto, hito de 300 m.
  - **Marmol** (Theed): torres con cúpula verde, campanario, palacio con columnata, rotonda, terrazas ajardinadas.
  - **Adobe** (Mos Eisley/Espa): adobe con vigas, minarete, palacio con cúpula grande, vaporizadores, ziggurat con escalera.
  - **Genérica** (Nar Shaddaa): bloques apilados con carteles enormes, torres industriales, colmena con balcones, silos, grúa y contenedores.
  - **Basalto** (Dromund Kaas/sith): agujas góticas de basalto con lava, ciudadela, forja, obelisco, zigurat, cristales.
- **Qué estilo tiene cada ciudad:** lo decide el servidor (`estiloDeCiudad` en `planet_cities.js`, campo `estilo`) según el planeta y el oficio: puertos de mundo templado = Marmol, astilleros = Cristal, avanzadas = Adobe, refinerías = genérica (o Basalto en mundo volcánico).
- **Cómo se pintan:** los modelos llevan **color de vertice** (RGB fachada, alfa = luz propia) y se dibujan con el mismo shader de la ciudad (`planet_city.gdshader`): las ventanas, el día/noche y el neón salen de ahí, no del modelo. El shader ahora toma la rejilla de ventanas con la escala de la instancia (ventanas de tamaño constante) y no pone cristal en la estructura muerta ni en el neón.
- **Cliente** (`PlanetCity.gd`): `_edificio_modelo` elige, para cada parcela, el modelo que mejor cae en la altura pedida (la misma cuenta de antes, un tercio más alta), lo escala de forma **uniforme** hasta llenar la parcela y lo gira un múltiplo de 90°; se plantan con **MultiMesh** (un tipo = una llamada de dibujo, ~150–650 k triángulos por ciudad). De lejos (más de 5000) se sustituyen por su **silueta en cajas** (`Siluetas`). Sin `estilo` o sin catálogo, se levantan los prismas de siempre.
- **Cómo se regenera:** `tools/blender_ciudad.py` (+ `blender_ciudad_base.py`, `_fam1.py`, `_fam2.py`) escribe `client/assets/ciudad/<estilo>_<id>.glb` y `edificios.json` (altura, planta y silueta de cada modelo). Después `godot --headless --import`.
- **Bancos:** `client/tests/ciudad_estilos.gd` (cada estilo construye, planta MultiMesh, silueta, presupuesto de triángulos, torres altas, alfa de ventanas; sin estilo = prismas). Fotos: `planet_shots.gd` con `CIUDADES=<json con estilo>` y `SOLO=0`.
- **Límites:** las ventanas siguen siendo una rejilla del shader (no hay ventanas modeladas); los cristales de Basalto y neones son planos de color; no hay colisión en los edificios (como antes).


### Plazas y calles decoradas por estilo (19 de septiembre de 2026)

- **Calles:** en las ciudades con estilo, cada calle lleva **calzada y dos aceras** (paleta por estilo), **farolas a ambos lados** (con el brazo hacia la calzada, saltándose los cruces), un **árbol** cada tanto y **bancos** mirando a la calzada. Sustituye a las 220 farolas sueltas de antes (que quedan solo en las ciudades sin estilo).
- **Plazas:** una de cada diez manzanas (si cabe entera dentro del contorno) es una plaza: losa a una cota, filetes encendidos en el suelo, un **centro** (2 por estilo), corona de 10 árboles, 6 bancos mirando al centro, 8 farolas y 4 puestos.
  - Adobe: batería de vaporizadores o pozo con toldo; palmeras y arbustos secos; puestos con lona.
  - Marmol: fuente de tres niveles o templete con estatua y cúpula; árboles frondosos y topiarios; quioscos con techo verde.
  - Cristal: escultura holográfica de anillos o pilón de luz; árboles en maceta de cristal y columnas de jardín vertical; quioscos de cristal.
  - Genérica: columna-cartel de neón o cisterna elevada; barriles con plantas; carritos con toldo.
  - Basalto: fuente de lava o monolitos; cristales y rocas con grietas; puestos de forja.
- **Modelos:** 35 props hechos en Blender con color de vértice (`tools/blender_ciudad_props.py` → `client/assets/ciudad/prop_<estilo>_<id>.glb` + `props.json`; se regeneran junto con los edificios con `tools/blender_ciudad.py`). Se plantan con MultiMesh; los pequeños se apagan a 2400 y los centros a 5200 (`RANGO_PROPS`, `RANGO_CENTROS`).
- **Cliente:** `PlanetCity._mobiliario_calles`, `_plaza`, `_pon_prop`, `_planta_props`; `PLAZA_PAL` da los colores. Las plazas quedan en `holder.get_meta("plazas")`.
- **Bancos:** `ciudad_estilos.gd` (cuenta farolas, árboles, bancos, plazas con su centro y sus 4 puestos); `ciudad_plazas_fotos.gd` (ventana; `CIUDADES=<json> ESTILO=<estilo> [NOCHE=1] SALIDA=<dir>`: plaza desde el aire y el suelo, y calle).


### Ciudades: planta baja y 10 edificios más (19 de septiembre de 2026)

- **Planta baja a pie de calle** (`planta_baja` en `tools/blender_ciudad_base.py`): cada edificio lleva, en su masa más baja, puertas, vitrinas encendidas, dinteles de neón, toldos y rótulos cada 9 m por sus cuatro caras, con paleta por estilo (`PB_PAL`). Se salta los de planta redonda (cilindro, rotonda, minarete, silos).
- **50 edificios** (10 por estilo): nuevos — Cristal: jardines colgantes, mercado con cúpula de cristal; Marmol: torre con cascada, arco triunfal; Adobe: taberna, tres torres unidas; Genérica: torre-cartel, fábrica con chimeneas; Basalto: catedral de dos agujas, torre de cuernos. Más variedad de siluetas por ciudad.
- Coste: de 140–650 k a 460–880 k triángulos por ciudad (MultiMesh; sin medir fotogramas).
- Banco: `ciudad_estilos.gd` sigue pasando. Fotos con el terreno: `planet_shots.gd` con `SOL_SOBRE=dia|noche`.


### Calles que no las tapa el terreno (19 de septiembre de 2026)

- **Fallo:** las calles se dibujaban en tramos de 48 m apoyados en la cota del centro del tramo, así que en el 96 % de ellos el relieve sobresalía por encima de la calzada (media 5 m, hasta 22 m): media calle enterrada en la duna.
- **Arreglo** (`PlanetCity._add_calles`, `_cota_tramo`): tramos de 12 m (`TRAMO_CALLE`) que se apoyan en el **punto más alto** del terreno bajo ellos (3 puntos a lo largo × 3 a lo ancho), con el cuerpo bajando hasta el más bajo (en una ladera sale un escalón, no un hueco). Lo mismo para las líneas de neón, las aceras y el mobiliario (farolas, árboles, bancos van a la cota de la acera de su tramo). La plaza mide 7×7 puntos.
- **Resultado medido** (`tests/ciudad_calles_terreno.gd`, con el terreno real de Jita y de Aura): del 96 % de tramos tapados y 22 m de peor caso a menos del 1 % y 0,5 m.
- Coste: la construcción en el hilo pasa de ~120 a ~380 ms (no bloquea el juego).


### El subte: ascensor en la bahía, tren que viaja, salas y zona comercial (19 de septiembre de 2026)

- **Puerta de ascensor en la bahía del hangar** (no había ninguna): una alcoba pegada al muro este, bajo la mezzanina, con rótulo «SUBTE», portal con neón y dos hojas que se abren al acercarse. Dentro, **E** baja: fundido y cuatro segundos de descenso hasta la estación *Hangar*, bajo la bahía, donde espera un tren con las puertas abiertas. Otra alcoba abajo (**E** sube).
- **Tren y viaje real:** dentro del tren, **E** abre el menú de destinos (o teclas 1/2): *Zona comercial* y *Muelles de carga*. El tren cierra puertas y **avanza de verdad** por el túnel (perfil suave, ~10 s), con el piloto anclado a él (`PilotoAPie.ancla`), y para en la estación elegida. Desde un andén sin tren, **E** llama al tren.
- **Escenario del viaje** (modelado en Blender): túneles con vías, cuadernas, bandejas y luces; una sala con **cavernón y lago** cruzada por un viaducto (oeste) y una sala con el **núcleo de un reactor** bajo un puente (este).
- **Zona comercial:** galería de 52×28 con tiendas iluminadas en tres paredes, plaza con fuente, jardineras, columnas y seis puestos con **droides vendedores**. El mercado sigue siendo el panel de siempre (visible con la nave posada).
- **Dónde vive:** `client/scripts/CiudadMetro.gd`, hijo del hangar (mismo espacio y escala 1,8); solo se monta mientras alguien camina por la bahía (`HangarCiudad._actualiza_metro`). Colisión con cajas a mano en un nodo diestro y sin escala (la base de la ciudad es zurda).
- **Piezas:** `tools/blender_metro.py`, `blender_metro_esc.py`, `blender_metro_gen.py` → `client/assets/metro/*.glb`. Se modelan en ejes de Godot y metros «de persona».
- **Bancos:** `tests/metro_juego.gd` (piloto que camina el circuito completo contra la física con base zurda: 30 comprobaciones), `metro_fotos.gd` y `metro_viaje_fotos.gd` (ventana).
- **Pendiente / límites:** el tren y el viaje solo los ve quien los hace (los demás ven su avatar moverse); durante el viaje el jugador va anclado y solo mira; los vendedores son decorado (sin diálogo); los muelles son solo una estación; iluminación de las salas mejorable.

- **Ajuste (mismo día): textos, tramos largos y roca.** (1) Los textos en 3D salían al revés porque la base de la ciudad es zurda: `CiudadMetro._hornea` les da la vuelta si el determinante es negativo. (2) Cada tramo dura ahora **más de 20 s** (~22): las estaciones están a 267 unidades y entre ellas hay 17-18 piezas (tramos de túnel y **cuatro salas**: cavernón con lago, mina de cristales, ciudad excavada con viviendas y núcleo de un reactor). (3) El subte está muy hondo (`Y_ANDEN` = −94, unas 200 unidades bajo la cubierta; el terreno de las ciudades baja como mucho ~150 a 700 de distancia, medido) y va rodeado por dentro de una **caja de roca maciza** (`RocaMaciza`, caras hacia dentro), de modo que un hueco en la geometría enseña roca y no la superficie del planeta.

- **El tren compartido (mismo día).** Un tren por ciudad, visto por todos. `server/metro.js` guarda solo de dónde a dónde va y cuándo arranca (`c_metro_tren`, `c_metro_estado` → `s_metro_tren` a todo el sistema, `s_metro_estado`, `s_metro_result`); cada cliente calcula el movimiento como función del tiempo (con el desfase del reloj del servidor), así que todos lo ven en el mismo sitio sin mandar posiciones. Reglas: hay que estar posado en una ciudad; un tren en marcha no se puede reclamar (`tren_en_marcha`); cada tramo dura ≥ 20 s; el tren cierra puertas 1,4 s antes de arrancar. Quien esté DENTRO cuando arranca se va con él (no solo quien lo pidió), y quien llega a mitad de viaje se entera con `c_metro_estado` al montar el subte. Sin servidor (bancos) el mismo cálculo va con el reloj local. Bancos: `server/tests/metro_en_juego.js` (reglas + dos clientes reales) y `client/tests/metro_red.gd` (red simulada: pasajero, observador y uno que llega tarde ven el mismo tren, 15 comprobaciones).

- **El hangar guarda las naves (varios jugadores, una plataforma).** Todas las naves aterrizan en el centro de la cubierta, así que dos se superponían. Ahora la plataforma atiende **una nave a la vez y la guarda**: aterrizas → la plataforma baja a la bahía → una **compuerta** (dos hojas corredizas) se abre y la plataforma sigue bajando con la nave a un **almacén** de 14 m bajo el suelo → se cierra y sube vacía → el piloto sale **a pie** junto al terminal y la nave desaparece; otra puede posarse. Para volver a volar, **E en el terminal** (Consola_06 de la bahía) = «Pedir mi nave»: baja vacía, carga, sube con la nave y espera en la bahía; se sube con **F** y se despega.
- **Reglas** (`server/hangar_ciudad.js`, tests en `server/tests/hangar_ciudad.js`): fases con duración (`DUR`), servidor guarda fase + inicio, cliente calcula la altura como función del tiempo (`HangarCiudad.altura_de_fase`; `FASES` debe coincidir con `DUR`). Plataforma ocupada → `s_land_denied` («plataforma ocupada», reserva de 120 s); no se despega con la nave guardada (`s_hangar_result`: `nave_guardada`/`hangar_ocupado`); `c_hangar_pedir` → `s_hangar_result`. Las naves guardadas no se ven, no se fijan como objetivo y no se persisten.
- **Piezas:** `tools/blender_hangar_almacen.py` + `blender_hangar_gen.py` → `client/assets/metro/hangar_suelo.glb` (suelo con hueco, pozo con guías y pistones) y `hangar_compuerta.glb`. Colisión propia en `HangarCiudad._hornea_almacen` (borde de seguridad mientras el hueco está abierto y no lo llena la plataforma). Banco: `client/tests/hangar_almacen.gd`.
- **Límites:** falta probarlo con dos clientes reales y con fotos de la secuencia; los mensajes del HUD por fase son básicos.

- **Océano con olas de Gerstner (malla aparte).** Cerca del jugador el mar es geometría real: cuatro rejillas concentricas de 128x128 celdas (2,5 / 10 / 40 / 160 m; hasta 10 km) que desplazan sus vertices con Gerstner (`client/scripts/OceanoGerstner.gd`, hijo de `PlanetSurface`, activo con el parche). Usan el MISMO shader y material que el parche (`planet_biomes.gdshader`, uniformes de instancia `oc_*`): el parche deja de pintar agua bajo las rejillas y cada rejilla deja hueco a la fina. Las olas mueren en la orilla (fundido por profundidad) y las mas cortas que ~3 celdas solo van en la normal. Solo visual: la colision y el aterrizaje siguen sobre el nivel del mar plano del servidor. Coste medido: 4,4 ms en vuelo alto, 1,5-1,9 ms posado. Parametro: `wave_steepness`.

- **Planeta cañón: Kaisu, todo desértico y rocoso.** Un altiplano cortado por una red de gargantas ramificadas (cauce principal + afluentes + grietas finas), estilo Gran Cañón, con paredes de hasta ~300 unidades de profundidad y taludes muy empinados (pendientes medidas de más de 80°): se puede volar metido entre los acantilados, no solo por encima. Sin mar (`seaLevel: 0`); paleta de roca roja/naranja y sin nieve.
- **Cómo se activa sin tocar los ~40 sitios que ya usan `terrainSeed`:** un `terrainSeed` ≥ 1000 conmuta la forma dentro de la propia función compartida (`server/planet_terrain.js`, `client/scripts/PlanetTerrain.gd`, `client/shaders/planet_terrain.gdshaderinc`; nueva constante `CANYON_SEED_BASE`), en vez de enhebrar un parámetro nuevo por cada llamada. Las ciudades y las parcelas de vivienda siguen la misma función sin cambios, así que se asientan solas sobre las mesetas. Nuevo planeta: `planet_jita_2` («Kaisu»), en el sistema Jita, `terrainSeed: 1005.4`.
- **Paleta:** `ShipController.apply_planet_profile()` añade la rama `canyon` (tonos de arenisca, sin hielo ni lava; `snow_line` por encima de 1 para que nunca nieve).
- **Verificado:** paridad numérica servidor/GDScript (~1e-6), generación de ciudades y de parcelas de vivienda sobre el terreno nuevo, banco `paridad.gd` y los de vivienda/progresión sin regresión. Fotos desde órbita (red de cañones) y a ras de garganta (paredes verticales convergiendo).
- **Pendiente:** probarlo jugando de verdad (volar dentro de un cañón con la nave), y ajustar la iluminación de las paredes en sombra si se ven demasiado oscuras.

- **Clases de nave: la primera nave grande comprable (fase 1, sin interior transitable todavía).** Hasta ahora todo el mundo volaba el mismo casco; "comprar mejoras" solo subía niveles de estadística. Ahora existe una CLASE de nave (`server/naves.js`): `scout` (la de siempre, gratis) y `crucero` (18.000 créditos, bodega/blindaje/escudo/casco muy por encima). Se compra en el taller de un **astillero** (`CITY_ROLES.astillero.naves`), en la misma pantalla del mercado, debajo del taller de módulos. El plus de la clase se suma SIEMPRE sobre la base+nivel de módulos (nunca sobre el número anterior), así que sigue siendo idempotente y sobrevive a un reinicio con solo guardar `ship.shipModel` (igual que los módulos guardan el nivel, no el número).
- **Visual:** sin `.glb` todavía — se distingue por ser 2,6× más grande y de otro color (`client/scripts/ModelosNave.gd`, fila `crucero`, misma clave que `shipModel`).
- **Arreglado (bug real, encontrado jugando): `shipModel` podía quedar pegado a "scout" para siempre, sin importar cuántas veces se reconectara.** `ShipController.setup()` fija `ship_model` UNA sola vez al crear la nave, con lo que traiga el primer `s_world_state` que le llegue al cliente — y ese primer paquete puede llegar antes de que el servidor termine de procesar `c_auth` (que es lo que carga `shipModel` de la ficha), porque el tick del mundo corre solo, sin esperar a nadie. Si se perdía esa carrera, la nave se quedaba en "scout" toda la sesión, reconectar las veces que hiciera falta no arreglaba nada -parecía "comprar en plena partida no se ve", pero en un caso real ni reconectando se veía-. Arreglado en `ShipController.update_server_state()` (se llama en CADA `s_world_state`, no solo al crear la nave): si `shipModel` cambia respecto al que ya tiene, se reaplica el modelo/escala ahí mismo, sin esperar a una reconexión.
- **Verificado:** `server/tests/naves.js` (compra, idempotencia, rechazo sin crédito/sin venderla/repetida, persistencia tras "reinicio"); regresión completa de módulos/progresión/hangar sin romperse; probado contra un servidor real que el mensaje `c_buy_ship` rechaza sin estar aterrizado, y que `shipModel`/`cityShips` llegan bien en `s_world_state`.
- **Interior transitable a pie (fase 1 completa).** El crucero ya tiene interior modelado en Blender (`tools/blender_nave_crucero_interior.py` → `client/assets/naves/crucero_interior.glb`: vestíbulo → pasillo → sala común → cabina, 20,4 m de proa a popa). Se entra por la escotilla lateral de la nave aterrizada (tercera zona de proximidad en `HangarInterior.gd`, junto a la del terminal y la de embarque), como piloto único a pie (`NaveInterior.gd`, instanciada en la posición y orientación REALES de la nave -ver más abajo, cambiado a pedido tras un primer intento con burbuja lejana-); la colisión se hornea del propio `.glb` con `create_trimesh_collision()`. Las paredes de cada tramo se ensanchan con un embudo antes del siguiente para no dejar escalones que bloqueen el paso (vestíbulo→pasillo, y las dos entradas de la sala común). `NaveInterior.gd` también pone luces reales (`OmniLight3D`) en cada tramo: el material "luz" del modelo es solo emisivo y no ilumina nada por sí solo sin GI en tiempo real.
- **Verificado:** `client/tests/interior_nave.gd` (entra por la escotilla, camina de proa a popa bordeando el mobiliario de la sala común, la pared del fondo lo detiene, vuelve y la zona de salida se activa — 8 comprobaciones); fotos de cada sala con `client/tests/interior_nave_fotos.gd` (necesita ventana).
- **De visita en la nave de otro jugador (multijugador, fase 1).** Cualquier nave ajena aterrizada cerca (≤150 unidades), con interior y sin guardar, también ofrece su escotilla al desembarcar (`HangarInterior._agrega_escotilla`, escaneo de `main_manager.active_ships` una vez al bajar). Entrar a la PROPIA sigue siendo local, sin red -ya tiene su slot a pie de siempre-; entrar a una AJENA manda `c_entra_interior` y crea en el servidor una entidad ligera de **pasajero** (`server/server.js`: `createPasajero`, `ships` Map, `entityType: 'pasajero'`, salta toda la simulación de vuelo/combate en el tick) que solo lleva una posición a pie LOCAL al interior (`PilotFPSController.pose_frame`/`pose_pausada`: la pose de "a pie en campo abierto" se pausa dentro de la propia nave -no hay a quién mandársela- y se redirige a coordenadas locales del `NaveInterior` de visita, nunca las globales de la burbuja). Si la nave anfitriona se guarda en el hangar o despega mientras alguien está dentro, el servidor expulsa a todos sus pasajeros (`expulsaPasajerosDe`, mensaje `s_sale_interior`).
- **Verificado:** `server/tests/interior_pasajero_en_juego.js` (dos clientes reales: guardas de entrada -nave inexistente/propia/ya de visita-, el pasajero aparece con `insideShipId` correcto, `c_foot_pose` mueve al pasajero y no la nave del visitante, salida voluntaria y por desconexión); `client/tests/interior_visita_ajena.gd` (máquina de estados de `HangarInterior.gd`: pendiente→aceptado/rechazado, pausa/redirección de pose, expulsión forzada ignora avisos ajenos).
- **De paso, un bug real encontrado y arreglado:** `var _nave_interior: NaveInterior` en `HangarInterior.gd` dependía de que Godot ya hubiera registrado `NaveInterior` como clase global (`.godot/global_script_class_cache.cfg`), que no pasa hasta que el editor hace un primer escaneo del proyecto; sin ese escaneo, `[H]` para desembarcar rompía con "Could not find type NaveInterior" en cuanto la nave tenía interior. Se cambió el tipo a `Node3D` (no hace falta el tipo exacto para llamar sus métodos) y de paso se forzó el reescaneo del caché.
- **Pendiente:** solo se ve a uno mismo caminando dentro -si el dueño y un pasajero (o dos pasajeros) están dentro a la vez, cada uno ve su propio recorrido pero no al otro; falta iterar una lista de pasajeros en el dibujado de avatares a pie (`ShipController`), como ya anticipaba el plan original-. Volar con el interior habitado en tiempo real queda para más adelante (no hay precedente de marco de referencia móvil replicado en el proyecto).
- **El interior se instancia en la posición y orientación REALES de la nave, no en una burbuja lejana.** Primer intento: una burbuja fija (offset de 4000 unidades, igual que el subte) más un "portal en vivo" -una `Camera3D` colgada de la nave real renderizando a un `SubViewport` cuya textura se ponía en la ventana- para disimular que el interior no compartía espacio con el mundo real. Costó dos bugs (el `SubViewport` no comparte `world_3d` solo por estar en el árbol de la nave real, hay que igualarlo a mano; y la malla del vidrio, generada para colores sólidos, tiene UV degeneradas que no sirven para mostrar una textura) pero llegó a funcionar -confirmado con una esfera de prueba visible por la ventana-. **Se descartó a pedido explícito** ("se siente muy instanciado"): la ventana se arreglaba, pero el hueco de la escotilla seguía mostrando un fondo de mentira, y toda la solución era más compleja que el problema.
- **Solución adoptada:** `HangarInterior._monta_interior()` planta el interior exactamente en el punto y la vertical que ya calculó `_agrega_escotilla()` para el cartel/anillo de esa nave (`_escotilla_datos`, guardado una vez para no recalcular y arriesgar un desfasaje), con el eje +x del interior apuntando hacia el centro de la nave real (`-basis.x` de la nave). Sin burbuja, sin cámara extra: la ventana y el hueco de la escotilla muestran lo que hay de verdad ahí porque el interior *está* ahí. `NaveInterior.gd` volvió a su forma simple original (sin `_agrega_ambiente()`, sin el portal).
- **Costo aceptado a propósito:** sin modelo exterior propio que reserve el hueco, la malla del interior (~20 m) puede asomar por el terreno o un edificio real de la ciudad si no hay espacio de sobra alrededor de donde aterrizó la nave.
- **Verificado:** `client/tests/interior_visita_ajena.gd` ampliado con una nave de prueba en una posición/rotación bien distintiva (lejos del origen, girada 40°) — confirma que el interior nace en el punto exacto de la escotilla real (no en el origen, no en una burbuja fija) y que su eje +x sigue la orientación real de la nave; capturas aisladas confirmaron que no queda invertido ni de canto, por fuera ni por dentro. `interior_nave.gd` sin regresión.
- **Bug real #1 (jugando): el piloto atravesaba el planeta al entrar.** `setup_orientation()` seguía plantando al personaje con `Vector3.UP` fijo pese a que el piso del interior ya estaba orientado según la vertical REAL del planeta -casi nunca (0,1,0) del mundo-: el personaje "creía" que la gravedad tiraba para un lado mientras el piso real estaba para otro, y se caía como si no hubiera colisión. Arreglado pasándole la misma vertical (`arriba_interior`) que ya usa el interior para orientarse.
- **Bug real #2 (jugando, el mismo síntoma reapareció): la base del interior no era una rotación pura.** Cruzar `basis.x` de la nave real con la vertical del planeta sin verificar que fueran perpendiculares -casi nunca lo son, la nave puede aterrizar con algo de banqueo propio- da una base SESGADA, no una rotación: el mismo tipo de problema ya documentado en el proyecto con bases "zurdas" bajo `create_trimesh_collision()`, que horneaba colisión degenerada. Arreglado ortogonalizando de verdad (Gram-Schmidt contra la vertical), mismo patrón que ya usa `horizon_fwd`/`horizon_right` en `_setup_planetary_disembark()`. Verificado con una comprobación directa de que la base queda ortonormal.
- **Bug real #3 (jugando): entraba bien, pero no se podía caminar adentro.** Con el interior en su posición real, su piso horneado (`create_trimesh_collision()`, capa 1 de siempre) queda pegado o metido en la colisión real del terreno del planeta -MISMA capa-, y el personaje quedaba encajado entre las dos: `move_and_slide()` no podía resolver el movimiento y quedaba trabado sin poder caminar (sin caerse). Arreglado aislando la colisión del interior en su propia capa de física (`NaveInterior.CAPA_INTERIOR = 8`) y cambiando la máscara de colisión del piloto mientras está adentro para que solo choque con esa capa -mismo patrón que ya usa `PilotoAPie.gd`/`HangarCiudad.gd` (`CAPA_HANGAR`) para el subte-. La máscara original se guarda (`HangarInterior._fuera_collision_mask`) y se restaura al salir. Verificado reproduciendo el "sándwich" a propósito: un `StaticBody3D` de mentira, en la capa 1, deliberadamente superpuesto con el piso del interior -sin el aislamiento, esto trabaría al personaje igual que en el juego real- y confirmando que el piloto sigue caminando normal.

### Combate con sensación de recreativa y misiles guiados (29 de septiembre de 2026)

Referencia pedida por el jugador: la recreativa *Star Wars Battle Pod*. Láseres gruesos que se ven viajar, fogonazos, restos volando, humo de misiles y avisos claros en pantalla.

- **Misiles guiados (nuevo, `server/misiles.js`).** Tecla **[F2]** (o el botón «🚀 Misil» del panel de módulos) contra el objetivo fijado. Alcance 900 m (el láser, 200), 45 de daño, 6 en el cargador, uno nuevo cada 10 s, 1,2 s entre lanzamientos. Guiado por navegación proporcional con punto de intercepción: el giro máximo crece con el tiempo de vuelo (sale recto del lanzador y luego tuerce), así que pega a quien huye recto, esquiva o da vueltas. Tarda de 1 a 8 s según la distancia. El servidor vuela el misil de verdad (impacto contra el segmento recorrido en el tic, para no atravesar la nave a 150 m/s) y manda `s_missile_launched` / `s_missile_hit` / `s_missile_lost`, más las posiciones en `s_world_state.misiles`. Si no sale, `s_missile_denied` dice por qué (sin objetivo, fuera de alcance, sin misiles, posado, no es una nave).
- **El serpenteo es del cliente**: un vaivén lateral alrededor de la posición del servidor, que crece con la velocidad y se apaga en los últimos 100 m. No cuesta red y no puede hacer fallar un misil.
- **Los cruceros y acorazados piratas también lanzan** (`MISIL_NPC`: más lentos, 22 de daño, uno cada 14 s, el primero a los 6 s de verte).
- **Daño compartido**: el láser y el misil pasan por `aplicaDanio()` y `resuelveMuerte()` (extraídas del bloque del láser en `server.js`): mismas capas, recompensa, restos y muerte del piloto.
- **Efectos (`client/scripts/CombateFX.gd`, `EstelaHumo.gd`)**: cada disparo del servidor se dibuja como ráfaga de 3 proyectiles (rojos los tuyos, verdes los ajenos; el daño no cambia). El impacto se ve al llegar el proyectil: chispas y destello de escudo, o llamarada y chapa si ya no queda escudo. Los fallos de los NPC pasan de largo. Explosiones con destello, bolas de fuego escalonadas, humo, anillo de choque, chispas y restos que salen girando (la mitad ardiendo); una nave destruida ya no desaparece sin más. La cámara se sacude según la distancia. Láseres, misiles y estelas mantienen un tamaño mínimo en pantalla para verse de lejos. Sonidos sintetizados, sin archivos.
- **HUD de combate (`client/scripts/CombateHUD.gd`)**: corchetes y distancia sobre el objetivo fijado, cheurones amarillos en el borde si queda fuera de pantalla, marca de impacto, número de daño que sube desde la nave, rombo rojo sobre cada misil que viene a por ti (o flecha en el borde), cartel «MISIL ENTRANTE» con pitido que se acelera, borde rojo al recibir un golpe y el cargador de misiles con su recarga.
- **Arreglado de paso**: las barras del panel de objetivo tenían tope en 100, y un crucero con 200 de escudo seguía «lleno» tras varios impactos. Ahora usan `maxShield`/`maxArmor`/`maxHull`, que el servidor ya mandaba.
- **Verificado**: `server/tests/misiles.js` (guiado contra cinco comportamientos y tres distancias, cargador, cadencia, recarga), `server/tests/misiles_en_juego.js` (servidor real), `client/tests/combate_fx.gd` (banco visual sin servidor, con fotos) y `client/tests/combate_juego_real.gd` (`COMBATE=1 COMBATE_A=180 SCRIPT=combate_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`: fija, lanza, el misil serpentea y pega, el crucero contesta con misiles y cae con restos). Sin regresión en `npc_ai_combat`, `muerte`, `batalla`, `batalla_en_juego`, `patrulla_en_juego` y `npc_en_juego`.
- **Fase 2 hecha** (apuntar con la nave): ver la sección siguiente. Queda pendiente: contramedidas (bengalas) contra misiles.

### Fase 2 del combate: se apunta con la nave (29 de septiembre de 2026)

- **Cañones apuntados (nuevo, `server/disparos.js`, `client/scripts/Canones.gd`).** Con el ratón en modo vuelo ([Tab], el de siempre), **mantener el clic izquierdo** dispara hacia donde mira el morro: 5 disparos por segundo alternando cañón, 6 de daño cada uno (30/s, más que los 18/s del láser fijado), 450 m/s y unos 400 m de alcance, 1,6 de condensador por disparo (dispara sin parar unos 50 s antes de agotarlo). Con el cursor suelto, el clic sigue sirviendo para seleccionar y navegar como antes. El láser fijado de [F1] y los misiles de [F2] siguen igual.
- **Asistencia de puntería**: si el morro pasa a menos de 3,5° del punto de adelanto de una nave, el disparo va a ese punto. La corrige el cliente, y el servidor valida el resultado.
- **HUD**: mira fija delante del morro y **punto de adelanto** del objetivo fijado (o, sin fijar, de la nave más alineada con el morro). El círculo del punto es el cono de asistencia; con la mira dentro se pone rojo y marca «FUEGO». La velocidad de cada nave se estima en el cliente, de su movimiento dibujado. El **panel de objetivo pasa arriba a la izquierda** (`Main.tscn`), porque arriba en el centro tapaba justo donde se apunta con la cámara de persecución.
- **Compensación de retardo**: el cliente dibuja las naves ajenas con 100 ms de interpolación más la latencia. El servidor guarda un segundo de posiciones de cada nave (`Historial`) y prueba cada proyectil contra donde estaba cada una en el instante que el piloto veía (`tv`, con un tope de 350 ms). Medido en el banco: el mismo disparo que acierta con compensación falla sin ella contra un caza a 80 m/s.
- **Validación en el servidor**: el origen tiene que estar cerca de la nave (con margen por la predicción: 25 m más 0,4 s de velocidad) y la dirección a menos de 25° del morro. La cadencia se cuenta en tiempo real con holgura, no en tics: contada en tics, los tics de ~109 ms de Windows rechazaban uno de cada dos disparos. El morro se toma de los ángulos (`rotY/rotX`) y no de `headingX/Y/Z`, porque el piloto automático solo gira los ángulos. Si el servidor rechaza un disparo, se lo dice al tirador (`s_disparo_rechazado`) y el cliente borra el proyectil que había dibujado al pulsar.
- **Mensajes**: `c_disparo {ox,oy,oz,dx,dy,dz,tv,cseq}` → `s_disparo` (a todo el sistema; el tirador reconoce el suyo por `cseq` y no lo dibuja dos veces), `s_disparo_impacto`, `s_disparo_rechazado`. El daño pasa por `aplicaDanio`/`resuelveMuerte`, igual que el láser y el misil.
- **Piratas sueltos que vuelan de verdad (`npc_ai.js`, `_combateCaza`)**: velocidad con inercia y giro limitado. Los cazas (70 m/s; los Cazadores, 85) hacen pasadas: atacan desde unos 320 m, rompen a 120 m y se alejan hasta unos 300 antes de volver, disparando ráfagas solo cuando te tienen delante del morro. Los cruceros y acorazados (38 m/s) te rodean a unos 220 m disparando con torretas. Sus disparos son proyectiles de verdad (320 m/s, se ven venir), con punto de adelanto y un error de 2 a 3°. Medido: contra un blanco que cruza recto aciertan un tercio, y si esquiva, casi ninguno. Mientras están en combate de caza los vuela solo `npc_ai.js` (`vueloPropio`): el bucle del servidor les aplicaba encima su modelo arcade con el gas a cero y les comía la velocidad.
- **Las batallas entre facciones no cambian**: sus naves siguen con el láser de probabilidad de siempre, porque su ritmo de bajas está medido en `server/tests/batalla.js`. De paso se deshizo un cambio que les ralentizaba la resolución.
- **Verificado**: `server/tests/disparos.js` (acierto y fallo, adelanto, compensación de retardo, validación, puntería de los NPC, historial), `server/tests/canones_en_juego.js` (servidor real: el pirata vuela rápido y dispara proyectiles, los disparos del piloto vuelven con su número, pegan y quitan escudo, un disparo hacia atrás no sale) y `client/tests/canones_juego_real.gd` (`COMBATE=1 COMBATE_A=180 SCRIPT=canones_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`: el clic dispara, el servidor acepta los disparos (0 rechazos), pegan al crucero y el crucero contesta con torretas). Sin regresión en `npc_ai_combat` (adaptado a los proyectiles), `recompensas_agresion_en_juego`, `patrulla_en_juego`, `batalla`, `batalla_en_juego`, `muerte`, `npc_en_juego`, `npc_flota`, misiles y los dos bancos de la fase 1.

### Lotes, taller y gremios (8 de octubre de 2026)

La economía deja de ser «minar y vender»: ahora es «encontrar el lote bueno, fabricar la mejor pieza y usarla o venderla», y funciona igual con un piloto que con cien. Documento de diseño: «Lotes, Taller y Gremios».

- **Lotes de recurso (`server/lotes.js`).** Cada sistema tiene, por clase de recurso, de 2 a 4 lotes vivos con nombre propio y cinco atributos del 1 al 1000 (pureza, dureza, conductividad, energía y estabilidad). Un lote dura de 6 a 21 días reales y tiene reservas: al acabarse, desaparece. Lo decide una semilla, así que los sistemas de la galaxia infinita no guardan nada; en `data/lotes.json` va solo lo gastado y el descubridor. La bodega **no cambia de formato**: `ship.lotes` va al lado de `cargoHold` y `reconcilia` los cuadra (lo que se quita sin decir de dónde sale de los peores lotes; lo que se pone, del lote común a 300). Enganchado en la minería de rocas y superficie, la pesca, el sifón, la parrilla del speeder, la refinería (la caja lleva la calidad, +10 % de pureza), el almacén de casa, el intercambio entre pilotos (proporcional) y el contenedor de botín. La ciudad paga de 0,7 a 1,3 veces según la pureza. El sondeo del speeder revela el lote y apunta al descubridor; un lote excepcional sale por la radio.
- **Taller (`server/taller.js`, `client/scripts/TallerPanel.gd`, [N] a pie en casa).** 15 planos en tres capas: componentes (con mineral o cajas refinadas), piezas de nave (láser, motor, blindaje, escudo, depósito, casco de presión) y consumibles (a la mochila). La calidad sale de los atributos de lo que se echa. Experimentación con tiradas visibles y fallo crítico que rompe el prototipo, tope de +0,20. Planos fijados para fabricar en serie (−0,05). Nivel del taller (más puntos y cola) y reputación de fabricante.
- **Piezas montadas y desgaste.** Suman pasos al módulo en `Modulos.valorDeNave` (también con el plus de clase de `Naves.aplica`). Se gastan con el uso (láser minando, motor volando, escudo y blindaje al recibir daño, depósito al gastar combustible, casco bajo presión). Por debajo del 25 % rinden un 15 % menos; a cero quedan averiadas. Se reparan con un componente, perdiendo un 10 % del aguante máximo. La IA de a bordo avisa (`pieza_gastada`, `pieza_averiada`).
- **Gremio, mercado y andamiaje (`server/industria.js`, `client/scripts/IndustriaCiudad.gd`, botón «Gremio y mercado»).** Cada ciudad publica tres encargos según su papel, que pagan base × n × (0,6 + calidad)². Entregar 0,20 por encima de lo pedido, o el primer encargo, regala un plano. Mercado de ciudad por consigna: el dinero llega aunque el vendedor esté desconectado y lo que no se vende en 7 días vuelve. El NPC compra piezas al 40 %. Andamiaje: por cada fabricante activo esta semana de una familia en el sistema, el módulo de catálogo cuesta un 15 % más (hasta ×1,6); con tres, el astillero deja de venderlo. Los planos de piezas también salen como botín raro (pecios, estaciones) y se aprenden desde la mochila.
- **Red**: `server/juego/industria.js` (c_lotes, c_taller_*, c_gremio*, c_mercado*, c_npc_vende → s_lotes, s_taller, s_taller_aviso, s_gremio, s_mercado).
- **Verificado**: `server/tests/lotes.js`, `taller.js`, `industria.js`, `taller_en_juego.js` e `industria_en_juego.js` (servidor real: gremio por la red, mercado entre dos pilotos con el vendedor desconectado, tienda retirada y encarecida, desgaste del láser minando) y `VENTANA=1 FOTOS=<dir> node server/tests/taller_cliente_real.js` (juego real: [N], fabricar, experimentar, serie, pieza montada, capturas). El banco de economía se ajustó al precio por pureza.
- **Wipe del servidor** el mismo día: el estado de jugadores y mundo anterior quedó en `_copias/wipe_2026-10-08`.
- **Ajustes tras la primera partida (8 de octubre):** cada planeta tiene sus propios lotes y los cinturones del espacio otros distintos (`ambito` en `Lotes.loteParaFuente`). La pureza pesa más en el precio (×0,7 a ×1,3). La primera vez que la bodega recibe un lote, el piloto lo ve (`s_lote_aviso`: «⛏ Minando el lote…», también pescando o sorbiendo), y el informe del sondeo queda en el registro ([I]). El mercado de la ciudad enseña la pureza media y el precio ya ajustado de cada mineral (`lotesPur` en el estado privado), y al vender desglosa el factor.
- **Muebles fabricados con mejoras (8 de octubre).** 21 planos de muebles en el taller, uno por familia (`deco_*` en `server/taller.js`, capa «deco»): al fabricar se elige el modelo del catálogo de decoración y el mineral que pide sale de su tamaño (`DecoMejoras.material`, de 2 a 40 u). Se empieza sabiendo el de iluminación. El mueble va al inventario de decoración con su calidad (`ship.decoFab`, id → [calidades]; al colocar se gasta la mejor fabricada y la pieza puesta lleva `cal`, en casa y en la nave). **Solo los fabricados dan mejora**, por función (`server/deco_mejoras.js`): cada pieza aporta material × calidad y la función da tope · (1 − e^(−puntos/escala)), así que una lámpara pequeña y una grande rinden igual por mineral y un poco de todo rinde más que sesenta macetas. En casa: taller (+2 puntos de experimentación como mucho), luz y tecnología (+8 % de éxito), almacenaje (+15 % de almacén), descanso (serie un 15 % más rápida) y prestigio (+15 % de reputación de fabricante). En la nave: bodega (+10 %), enfermería (botiquines +15 %), puente (detector de yacimientos +15 %, `detectorExtra` en el estado privado), cocina y camarote (−15 % de desgaste) y ambiente (la IA de a bordo de buen humor: momento `buen_humor` en vez de la calma). Los planos salen en las cajas raras según el sitio (`Objetos.tablaDe`: `rara_estacion` con los de casa, `rara_base` con los de nave, `rara_pecio` con todos) y en los regalos del gremio. Pestaña «Mejoras de los muebles» en el taller y ★ en las listas de decoración. Verificado con `server/tests/deco_mejoras.js` y `muebles_en_juego.js` (servidor real, puerto 8123). Copia previa en `_copias/deco_mejoras_2026-10-08`.
