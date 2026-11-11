# Pasajeros — Fase 1: el encargo sin cuerpos (plan, 31/10/2026)

> **Estado (31/10/2026): programada.** Servidor `server/viajeros.js` +
> `server/juego/viajeros.js`, ajustes en `server/ajustes/viajeros.js` (grupo
> Viajeros del mando), cliente `ViajerosPestana.gd` (pestaña de la terminal),
> `ViajerosHUD.gd` (tira "A bordo") y `ParteVuelo.gd`. Bancos:
> `tests/viajeros.js`, `tests/arbitro_viajeros.js`, `tests/viajeros_en_juego.js`,
> `tests/viajeros_cliente_real.js` (+ `client/tests/viajeros_juego_real.gd`).
>
> Lo que cambió respecto a este plan al programarlo:
> - **Teclas**: anuncio **[5]**, desvío **[6]** sí / **[7]** no. Ctrl+letra no
>   sirve: Ctrl baja la nave y A/S/X la mueven.
> - **El árbitro encontró que la curvatura ganaba siempre** por minuto (es
>   ~2× más rápida) y "lento y cómodo" no era una decisión. Arreglo: con
>   miedosos o turistas a bordo la curvatura es un desastre (−55 de confort
>   que **no se recupera**: los sustos bajan el techo entero); el tranquilo
>   paga tarifa económica (×0,75) para que llevar exigentes compense; pluses
>   del miedoso ×0,5 y del turista ×0,6; tarifa 17 cr/km. Resultado: con
>   apurados conviene la curvatura, con miedosos y turistas, a mano.
> - **El aterrizaje automático (c_land) no cuenta**: ni aplausos ni quejas.
>   El aplauso es para quien posa a mano.
> - Los sustos (curvatura, aterrizaje duro) no se recuperan; las G del camino
>   recuperan la mitad.

Idea general en `docs/pasajeros_idea.md` (borrador 2). Esta fase responde a
UNA pregunta: **¿llevar viajeros que te juzgan es divertido?** Todavía no hay
personajes que se vean, ni asientos ni terminales nuevas. Si la prueba de
fuego (al final) sale mal, se replantea antes de modelar nada.

En el código se llaman **viajeros** (`pasajero` ya se usa en 15 sitios para
el jugador que va en la nave de otro).

## Qué entra y qué no

| Entra | Queda para después |
|---|---|
| Encargos de viajeros en el tablón de los pueblos | Personajes visibles, fila, rampa (fases 2-3) |
| Solo dentro del mismo planeta, 15-150 km | Otro planeta / otro sistema (fase 5) |
| 4 tipos de viajero con deseos que chocan | Fugitivo, contrabando, pirata infiltrado (fase 7) |
| Confort medido con las G reales del servidor | Centro de masa, ventanilla que ladea (fase 4) |
| Curvatura con coste de confort por regla | Asientos colocables (fase 2): plazas fijas |
| Aterrizaje: aplauso o queja | Voces F5 nuevas (se usa texto + IA de la nave) |
| Anuncio previo de turbulencia | Andar por la nave en vuelo (proyecto aparte) |
| Un evento en ruta: el desvío | Línea regular, recurrentes, multijugador |
| Parte de vuelo con gráfico y reseña por viajero | Terminales `tp_` (fase 6) |
| Fianza por plaza, tasa de andén, tope por corredor | |

## 1. Servidor: `server/viajeros.js` (nuevo, sin sockets)

Copia el patrón de `server/contratos.js`: ofertas por puesto, aceptar,
`usadoS` que solo corre conectado, liquidar con recibo, guardado en
`data/viajeros.json`. Módulo propio y NO una categoría más de `contratos.js`:
no hay cajas ni muelle, y el confort no encaja en el recibo de cajas.

**Oferta** (por puesto, 2-3 a la vez, se reponen como las de carga):
```
{ id, origen, destino, km, plazoS, alcance:'local',
  viajeros: [{ nombre, tipo, sens, deseo, kg }],   // 1-4
  pagoBase, fianzaPorPlaza, tasaAnden, maravilla? , creado, caduca }
```
- Destinos: otros pueblos del mismo planeta a **15-150 km** de arco (con
  menos no hay oferta: ese viaje se hace en speeder).
- Plazo: con `ruta()` de contratos.js (`estimadoS`), holgura ×1,8 (apurado ×1,2).
- **Tope por corredor**: como mucho N ofertas por par de pueblos y hora.

**Contrato activo**: lo anterior más `token`, `usadoS`, por viajero
`{ confort: 100, quejas: [], estado:'a_bordo'|'bajado' }`, la serie del parte
de vuelo y los anuncios.

**Plazas**: en la fase 1 no hay asientos; `ajuste viajeros_plazas` = 4 (las
literas de la zona de tripulación). No se pueden aceptar más viajeros que
plazas libres sumando todos los contratos de viajeros activos.

### Los 4 tipos

| Tipo | Sensibilidad a G | Curvatura | Lo que paga extra |
|---|---|---|---|
| Apurado | ×0,4 | le da igual | llegar antes de la mitad del plazo (+25 %); se queja si vas lento |
| Miedoso | ×2,0 | −25 confort | confort final ≥ 80 (+30 %) |
| Turista | ×1,0 | −10 confort | pasar por la maravilla del encargo (+40 %) |
| Tolerante | ×0,6 | −5 confort | nada; los primeros encargos de un novato son de estos |

Las mezclas se generan para que choquen: un encargo de 3 lleva a menudo un
apurado y un miedoso juntos. **Turista** solo sale si hay una maravilla
(`server/maravillas.js`) cuyo desvío alarga la ruta menos del 35 %. Cuenta
como "visto" pasar a menos de 2 km, por debajo de 800 m de altura y a menos de
120 m/s durante 10 s.

### El confort (de 100 hacia abajo)

Se integra en el servidor, sin que el cliente pueda hacer trampa, a partir de
las `muestras` `{ade, lat, ver}` en g que ya produce cada subpaso del IFCS
(`server/juego/vuelo.js:363`):

```
exceso = max(0,|lat|-0,3)² ·k_lat + max(0,|ver-1|-0,35)² ·k_ver + max(0,|ade|-0,5)² ·k_ade
malestar += h · sens · exceso · (anuncio vigente ? 0,5 : 1)
confort = 100 - malestar   (recupera +0,5/s si exceso = 0 durante 20 s; tope 100)
```
Las ráfagas y la turbulencia ya salen en las G: no hace falta medirlas aparte.
Todos los `k_*` y umbrales van al catálogo de ajustes.

- **Curvatura**: la curvatura y el aterrizaje automático no pasan por el IFCS
  (no hay G). Al entrar en curvatura (`conexiones.js:537` y `:593`, donde se
  pone `isWarping = true`) se aplica el coste fijo de la tabla. Sin G ni
  recuperación mientras dure.
- **Aterrizaje**: `golpeDeAterrizaje(ship, impacto)` (`vuelo.js:605`) ya llega
  con la velocidad de toque. Por debajo de 0,6 m/s **aplausos** (+5 confort y
  suma para la propina), por encima de 2 m/s queja y −15·sens, y si
  `CargaFisica.IMPACTO_SUELO_SEGURO` se pasa, −35.
- **Quejas**: al cruzar 80 / 60 / 40 / 20 se apunta una queja con la hora
  (para el parte) y se avisa al cliente con una frase de ese tipo ("¡Más
  despacio, por favor!", "¿Falta mucho?" el apurado si vas lento).

### El anuncio previo ("abróchense")

Orden del piloto `c_viajeros_anuncio`. Durante 60 s, los picos de G pesan la
mitad. Para que no se use sin pensar:
- si en esos 60 s **no** llega ningún pico, baja la **credibilidad** del piloto
  en ese viaje (el siguiente anuncio dura menos y amortigua menos);
- si llega un pico, sube. Premia leer el viento y las nubes antes, no después.

### El evento en ruta: el desvío

Una vez por viaje, con probabilidad (ajuste) y solo con más de 60 s de vuelo
por delante, un viajero pide **cambiar de destino** a otro pueblo a ±40 % de
distancia, pagando ×1,6 su parte. El piloto acepta o rechaza en 20 s.
- Si acepta, ese viajero baja en el nuevo pueblo y los demás siguen al original.
  El viaje pasa a tener **dos paradas** y hay que decidir el orden.
- Si rechaza, ese viajero −10 de confort y queda una línea en la reseña.

Para la fase 1 alcanza con este evento. "Me bajo antes" y "el bebé" son el
mismo mecanismo con otra frase y se suman en la fase 4.

### Embarque y desembarque (sin cuerpos)

- **Aceptar**: a pie junto a la terminal del pueblo, como la carga
  (`aceptaContrato` en `juego/contratos.js:125`, `ALCANCE_TERMINAL`). Se
  cobran la fianza (por plaza) y la tasa de andén.
- **Embarque**: los viajeros pasan a `a_bordo` cuando el piloto sube a la nave
  y la nave está **posada en la pista** del pueblo de origen (radio de
  `PISTA` en `pueblos.js:46` + margen). Hasta entonces esperan en el andén.
- **Desembarque**: posarse en la pista del pueblo destino y apagar, o bajar a
  pie. Bajan los de esa parada y se liquida su parte.
- **Abandonar**: se pierde la fianza y −8 de reputación; los viajeros vuelven
  al origen. (Que queden varados y otro piloto los rescate es de la fase 7.)
- **Desconexión**: el contrato se guarda; el plazo se pausa como el de la carga.
- **Muerte**: en `pierdeCargaDe` el contrato falla, se pierde la fianza y
  −10 de reputación; el texto dice que la guardia rescató a los viajeros. Sin
  muertes de civiles en esta fase.

### Masa

Cada viajero pesa unos 95 kg con equipaje. `cargaIFCS` (`vuelo.js:487`)
suma `kgViajeros / pesoMax`. Es una línea del lado del servidor y no rompe la
paridad: el valor ya viaja en `ifcs.carga`.

### Pago, reseña y reputación

```
por viajero: base(km) · [plazo] · [deseo cumplido] · f(confort)
f(confort): ≥90 → ×1,15 · 70-90 → ×1 · 50-70 → ×0,8 · <50 → ×0,5
propina: única, al final, solo si confort ≥ 85 y hubo aplauso; sale del pago
estrellas (1-5) = confort/20 redondeado, ±1 por el deseo
```
- Tarifa de embarque fija + tasa de andén por viajero: los tramos cortos casi
  no dejan nada.
- Objetivo de equilibrio: **rendir como la carga por minuto, ±20 %**, menos por
  kg y más por habilidad.
- La reputación va con la empresa del pueblo de origen (`Reputacion.aplica`),
  igual que la carga; la media de estrellas se guarda aparte para la fase 7.

### El parte de vuelo

Cada 2 s se apunta `{ t, gExceso, alt, vel, warp }` (máximo 600 puntos =
20 min) más las quejas, anuncios, el desvío y el aterrizaje con su hora. Va en
el recibo.

## 2. Pegamento: `server/juego/viajeros.js` (trozo nuevo de server.js)

Como `juego/contratos.js`: `conecta(ctx)`, mensajes y avisos.
- `c_viajeros_acepta`, `c_viajeros_abandona`, `c_viajeros_anuncio`,
  `c_viajeros_desvio {acepta}`.
- `s_viajeros` (ofertas del pueblo y contratos activos, como
  `s_mis_contratos`), `s_viajeros_evento` (queja, aplauso, desvío propuesto,
  liquidado con recibo).
- Ganchos en el bucle: en `volarIFCS`, después de las muestras y junto a
  `aplicaFisicaCarga` (`vuelo.js:364`), `Viajeros.paso(ship, muestras, h)`
  solo si lleva viajeros. Y en la entrada a curvatura y en
  `golpeDeAterrizaje`.
- La IA de la nave: momentos nuevos `viajero_queja`, `viajeros_aplauso`,
  `viajero_desvio` y `viajeros_llegada`, con variantes en
  `server/ia_nave/frases.js` y su humor de siempre ("El caballero del 2
  pregunta si este es su primer día. Le dije que sí.").

## 3. Cliente

- **Tablón** (`client/scripts/ContratosPanel.gd`): una pestaña **Viajeros**
  con cada encargo: destino, km, plazo, pago, plazas, la fila de viajeros con
  su tipo e icono de deseo, y la maravilla si hay turista.
- **"A bordo"** (nuevo `ViajerosHUD.gd`): una tira pequeña con una cara por
  viajero (verde, amarillo, rojo), el tipo, la línea de queja 4 s, y un
  indicador del anuncio con su credibilidad. Se oculta sin viajeros y con el
  modo foto (`ModoFoto.activo`).
- **Anuncio**: una tecla nueva, a elegir entre las libres (decisión pendiente).
- **Desvío**: tarjeta con el nuevo destino, el pago y la cuenta atrás.
  Aceptar o rechazar.
- **Parte de vuelo** (nuevo `ParteVuelo.gd`, con `UIStyle.modal`): la curva de
  G en el tiempo, la franja de la curvatura, marcas de quejas, anuncios y
  aplauso, la reseña de cada viajero y el recibo. Se abre al liquidar y queda
  en los recibos.
- `NetworkManager.gd`: los mensajes nuevos.

## 4. Ajustes

Todos los números nuevos en `server/ajustes/contratos.js`, grupo **Viajeros**:
plazas, distancias mínima y máxima, ofertas por pueblo, tope por corredor,
`k_lat/k_ver/k_ade` y umbrales, sensibilidades por tipo, costes de la
curvatura, umbrales de aterrizaje, duración y efecto del anuncio,
probabilidad y plus del desvío, fianza, tasa, multiplicadores de pago.

## 5. Bancos y árbitros

1. **`server/tests/viajeros.js`**, sin servidor, como `tests/contratos.js`:
   tablón (distancias, tipos, turista solo con maravilla), aceptar (plazas,
   fianza, tasa), confort con muestras sintéticas, aterrizaje, desvío y recibo
   línea a línea.
2. **`server/tests/arbitro_viajeros.js`**, adversarial, con dos partes:
   - **Economía**: simula estrategias con tiempos de `ruta().estimadoS`: tramos
     cortos en bucle, tramo medio, carga equivalente, aceptar y abandonar,
     llenar las plazas de tolerantes. Falla si los cortos rinden más por minuto
     que el medio, si aceptar y abandonar no pierde, o si los viajeros salen
     de ±20 % de la carga.
   - **Confort**: repite vuelos grabados o sintéticos (suave, brusco, con
     ráfagas, con curvatura, aterrizaje duro). Falla si el miedoso no es el
     más afectado, si al apurado no le conviene la curvatura, si un vuelo
     normal con cuidado y viento queda por debajo de 3,5 estrellas (que no
     sea frustrante), o si un vuelo temerario saca 5.
3. **`server/tests/viajeros_en_juego.js`**, con servidor real y `_mundo.js`:
   aceptar en la terminal, subir, despegar, entrar en curvatura, aterrizar en
   el destino y comprobar el recibo y la masa en `ifcs.carga`. Se basa en
   `cajas_en_vuelo.js` y `contrato_cliente_real.js`.
4. **Capturas** del tablón, de la tira "A bordo" y del parte de vuelo en el
   juego real, enviadas al móvil.

## 6. Orden de trabajo

1. `viajeros.js`: ofertas, aceptar, liquidar y guardar, más su banco.
2. Confort: integración con las muestras, curvatura y aterrizaje, más la parte
   de confort del árbitro.
3. Pegamento: mensajes, plazas, embarque y desembarque en pista, masa, muerte
   y desconexión.
4. Cliente: pestaña del tablón y tira "A bordo".
5. Anuncio y desvío (servidor y cliente).
6. Parte de vuelo y frases de la IA de la nave.
7. Ajustes en el catálogo y parte de economía del árbitro.
8. Banco en juego y capturas reales.

## 7. Prueba de fuego (la juega el usuario)

Elegir un corredor de 40-80 km entre dos pueblos, con relieve o viento a mitad
de camino, y hacer **10 viajes seguidos**. Preguntas:
- ¿El viaje 10 se sintió distinto del 1 por los viajeros y el clima?
- ¿Hubo al menos una decisión real por viaje (curvatura o no, desvío, rodeo
  por la maravilla, cuándo anunciar)?
- ¿El parte de vuelo enseñó algo ("acá fue el bajón")?
Si dos de tres son "no", se ajusta o se replantea antes de la fase 2.

## Decisiones pendientes

- Tecla del anuncio.
- Tono de las frases (con humor o sobrio): por ahora, el humor ácido de la IA
  de la nave, y viajeros más naturales.
- Si el tablón de viajeros sale en todos los pueblos o solo en los que tienen
  terminal de contratos (por ahora, los que la tienen).
