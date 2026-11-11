# Plan «Planetas ricos»

10/11/2026. Ideas tomadas de Starchitect (Star Citizen, parte de Genesis) y adaptadas a Open Void.
Árbitro: `node server/tests/arbitro_planetas_ricos.js` (medidas en `docs/plan_planetas_ricos_medidas.json`).

## Estado (10/11/2026)

**Fases 0 y 1 hechas y publicadas** en la beta 135, con **wipe total** en local y en el VPS: el mundo
nuevo nace ya con los cúmulos. Las partidas anteriores quedaron guardadas (ver `_copias/`).

| | Antes | Ahora |
|---|---|---|
| Pueblos por planeta grande | 10-12 | 27-33 (15-23 cabeceras nuevas) |
| Satélites / instalaciones | 0 | 64-81 satélites, 380-475 instalaciones |
| 90 % de la tierra a menos de X de un pueblo | 110-217 km | 29-37 km |
| Tierra a más de 50 km de un pueblo | 55-90 % | 0-1 % |
| Mitad de la tierra a menos de X de un destino | 33-50 km | 13-16 km |
| Pueblos del sistema de inicio en el mensaje de entrada | 0,92 MB | 1,61 MB |

Qué se hizo distinto de lo planeado, y por qué:

- **Las cabeceras son pueblos completos**, no aldeas reducidas, y van detrás de los de siempre en
  `planet.puestos` (ids `_puesto_12` en adelante). Así heredan tablón, pista, cantina, tienda, radar y
  mapa sin tocar el cliente. Los pueblos de siempre no cambian de id, sitio ni trazado (el árbitro lo
  comprueba: 0 de 58).
- **La función ya sale del sitio** (parte de la fase 2): minero donde hay mineral o yacimiento, costero
  junto al mar, científico en polos y comarcas raras, agrícola en lo verde. Faltan forajido y
  abandonado, y que cada función tenga economía propia (hoy usa la del tipo de puesto).
- **Los satélites llevan una instalación grande en el centro** (kit `hf_`, parte de la fase 4 adelantada):
  27 piezas en uso (`tools/blender_hitos_funcional_kit.py`) y 14 tipos con receta
  (`server/hitos_recetas/funcional.js`): planta de mineral, cargadero, granja, invernaderos, terminal de
  carga, parque de tanques, observatorio, radiotelescopios, centro logístico, estación de servicio,
  caserío, parque eólico, fortín y puesto de radar. Ocupan hasta 95 m del centro, con 3-5 hitos
  pequeños en corro a 140-180 m. Llegan, se detectan y se registran como cualquier hito (familia
  «Instalaciones» en el Cuaderno). En nieve no hay campos al aire libre; de noche llevan focos.
  Sin ver en el juego: fortín, observatorio, radiotelescopios, planta de mineral y cargadero (no hay
  ninguno en la cara de día del planeta de inicio; sí están comprobados en el servidor).
- **Los planos siguen viajando al entrar** (no a demanda): hacerlo a demanda obliga a rehacer cómo el
  cliente allana el terreno y lee el muelle. El mensaje pasa de 0,92 a 1,61 MB; el cliente admite 4 MB.
  Queda como mejora: mandar a demanda solo los interiores (el 40 % del peso).
- **Solo se unen a la red de caminos las cabeceras a menos de 95 km de la ciudad.** Encadenarlas todas
  daba 950 km de pistas, 5 s de generación y un mensaje de 450 KB.
- **Contratos locales por cercanía** (`CERCA_KM`, `CERCA_EXP` en contratos.js): el viaje mediano queda en
  61 km (antes 71; sin el peso serían 135).

Sin hacer de las fases 0-1: marcar el cúmulo en el mapa F4 y en el Cuaderno.

Bancos: `node server/tests/arbitro_planetas_ricos.js` y
`VENTANA=1 FOTOS=<dir> node server/tests/cumulos_cliente_real.js` (fotos en `_fotos_cumulos/`).
`NAVES_SIN_SECTORES=1` apaga los cúmulos para comparar.

## 1. Qué es Starchitect y qué nos sirve

Starchitect no dibuja terreno: decide **dónde** van los sitios y **con qué** se montan, a partir de los
datos del planeta. Lo que importa para nosotros:

| Idea de Starchitect | Qué significa | En Open Void |
|---|---|---|
| Jerarquía planeta → sector → cúmulo → sitio → pieza | Un sector es una región con identidad; un cúmulo, un grupo de sitios cercanos que tienen algo en común | **Falta.** Hoy hay sitios sueltos, sin región ni grupo |
| Colocación con sentido | La mina va junto al recurso, la granja donde el suelo y la temperatura sirven, el naufragio junto al antiaéreo | **Falta.** El tipo de pueblo sale del turno (`TIPOS[i % 5]`), no del terreno |
| Tres variables por sitio: estilo, función, dueño | Frontera / alta tecnología / utilitario · minería / granja / vivienda · legal / forajido / abandonado | Estilo: sí (5 kits por bioma). Función: 5 tipos fijos. Dueño: 5 empresas, sin forajidos ni abandonados |
| Cúmulo de ejemplo (15 sitios) | 1 centro de distribución → 3 bases → 4 minas → 7 cuevas | **Falta** |
| Los forajidos, lejos de los demás | La distancia cuenta la historia | **Falta** (las bases solo existen en áridos, 1-2) |
| Trabajo local | Tablón con encargos de los vecinos, para pasar la sesión en una región | A medias: hay tablones, pero el destino sale de todo el planeta |
| Biblioteca modular reutilizable | Las mismas piezas, otra disposición, otro entorno, otros ocupantes | **Ya está**: kits `pbi_/pn_/pt_/pe_/pm_`, `ru_`, 8 kits de hitos, `cm_`, `tp_` |
| Densidad mínima (~100 km en planetas de 1000 km) | Siempre hay algo a una distancia razonable | Proporcional a nuestro tamaño: ~8 km |

Lo que **no** copiamos: Planet Tech V5 (biomas emergentes, dispersión en GPU, terreno virtual, clima).
Eso ya lo cubren las comarcas, los impostores, `clima.js` y el cielo físico.

## 2. Relevamiento: por qué se ven vacíos

Medido por el árbitro sobre el mundo real (planeta de inicio y uno de cada familia cercana):

| Planeta | Tierra firme | Destinos sin hitos | Por 1000 km² | Tierra a >50 km de un pueblo | A un destino (mediana) | Pueblos en la zona de la ciudad |
|---|---|---|---|---|---|---|
| Samor VI (templado, 85 km) | 27 300 km² | 24 | 0,88 | 55 % | 32,8 km | 83 % en el 14 % de la tierra |
| Kazi VI (exótico, 80 km) | 43 200 km² | 25 | 0,58 | 75 % | 41,6 km | 92 % en el 8 % |
| Rosros VII (árido, 70 km) | 42 000 km² | 24 | 0,57 | 63 % | 40,1 km | 100 % en el 21 % |
| Pharikel I (helado, 95 km) | 42 500 km² | 21 | 0,49 | 90 % | 49,6 km | 100 % en el 6 % |
| Venyalu I (luna, 35 km) | 7 800 km² | 22 | 2,82 | 9 % | 14,6 km | 100 % en el 64 % |

Conclusiones:

1. **El problema no son los hitos** (6-7 por 100 km², 1 700-3 000 por planeta: el relleno fino ya está).
   Faltan sitios **medianos**: cada planeta grande tiene 12 pueblos, 3 ruinas, 2-3 maravillas y 3 cuevas.
2. **Todo está junto a la ciudad.** `ZONA_PUESTOS = 60 km` (puestos.js) mete los 10 pueblos en el 6-21 %
   de la tierra. El resto del planeta no tiene dónde aterrizar a hacer algo.
3. **La función no sigue al terreno.** El pueblo minero queda a 52-102 km del yacimiento, igual o peor
   que los demás.
4. **Las lunas (35-50 km) están bien de servicios**: solo necesitan el nivel fino.

## 3. El diseño

Cuatro niveles. Los dos primeros son nuevos; los hitos no se tocan.

**Sector** (~55 km de lado; 16-37 por planeta grande, 3-5 por luna). Región con identidad: una
**función dominante** y un **dueño**. Sale de la semilla y de los datos que ya existen:
comarca (`server/comarcas.js`, con su mineral), costa, pendiente, latitud, clima y distancia a la
ciudad. El sector de la ciudad es el que ya hay (sus 10 pueblos) y no se toca.

**Cúmulo** (uno por sector con tierra): una **cabecera** con servicios (pista, tablón, cantina o
tienda) y **3-5 satélites** a 1,5-6 km, colocados por regla:

| Arquetipo | Dónde nace | Cabecera | Satélites |
|---|---|---|---|
| Minero | comarca de roca o yacimiento cerca | apeadero de mineral | bocaminas, cribas, polvorín, una cueva |
| Agrícola | llano templado o exótico, húmedo | cooperativa | invernaderos, silos, estación de bombeo |
| Costero | a menos de 3 km del mar | embarcadero | secaderos, faro, astillero pequeño |
| Científico | maravilla, géiseres, cristales o polo cerca | observatorio | antenas, sondas, laboratorio de campo |
| Logístico | cruce entre dos cúmulos | depósito de combustible y carga | repetidoras, talleres, área de caravanas |
| Colono | lo que sobra | aldea | granjas sueltas, molino, pozo |
| Forajido | **lo más lejos posible** de ciudad y cabeceras legales | guarida | vigías, desguace, naufragio derribado |
| Abandonado | zonas hostiles (ventisca, lava, salar) | pueblo muerto | restos, lo que enlaza con salvamento |

**Sitio suelto** (nivel 3): un sitio menor por celda de 12 km con probabilidad 0,7 (130-200 por
planeta): granja sola, repetidora, venta de camino, refugio, torre meteorológica, pozo. A demanda por
zona, como los hitos: no viaja al entrar al planeta.

**Tres variables por sitio**, como Starchitect: *estilo* (el kit del bioma, ya hecho), *función* (el
arquetipo) y *dueño* (las 5 empresas, forajidos o nadie). El dueño decide ocupantes, botín y trato.

## 4. Objetivos medibles (los comprueba el árbitro)

| Objetivo | Hoy | Meta | Simulacro a 55 km |
|---|---|---|---|
| 90 % de la tierra a menos de X de un sitio con servicios | 110-217 km | 40 km | 30-36 km |
| Mitad de la tierra a menos de X de un destino | 33-50 km | 8 km | 5,5-5,9 km |
| Satélites por cabecera (mediana) | 0-1 por casualidad | 3 o más | 3-4 |
| Tiempo extra de generación por planeta | — | < 4 s | 0,1 s (solo buscar sitio) |
| Fichas nuevas en el mensaje de entrada | — | < 90 KB | 34-55 KB |

Con sectores de 55 km salen **16-25 cabeceras y 60-97 satélites** por planeta grande; 3 y 11 en la luna.

## 5. Condiciones que impuso el árbitro

- **D1 · Los ids de los pueblos son por posición** (`planeta_puesto_N`) y los guardan contratos y cajas.
  Lo nuevo va en lista aparte (`planet.cumulos`, como `planet.terminales`) con id propio
  (`<planeta>_c<sector>` y `_c<sector>_s<k>`). `generaPuestos` no se toca. **Sin wipe.**
- **D2 · La red de caminos nace en la ciudad y corta a 95 km**: 17 de 20 cabeceras quedan fuera.
  Cada cúmulo lleva su red propia (cabecera → satélites); entre cúmulos, ruta aérea de carguero.
- **D3 · Los contratos «locales» eligen destino entre todos los pueblos**: el viaje mediano pasaría de
  71 a 126 km. El destino se pesa por cercanía (mismo cúmulo > vecino > lejos) y lo lejano pasa a ser
  contrato «regional», con otro pago y otro plazo.
- **D7 · Los planos viajan enteros al entrar al planeta**: 28 KB por pueblo, 340 KB por planeta; con
  las cabeceras serían +600 KB. Lo nuevo manda solo la ficha y el plano se pide al acercarse.
- **D4 · Hitos**: un sitio nuevo **tapa** el hito que tenga debajo (`hitos.tapado`), no vacía su celda.
- **D5 · Tiempo**: generar un planeta ya cuesta ~3 s; lo nuevo va en el worker (`generador_sistemas.js`).
- **D6 · Mar y sierra**: el 24-27 % de los sectores cae en el mar. Fase aparte con cúmulos flotantes.

Corregido tras la primera pasada: la hipótesis «los pueblos no tienen vecinos» era falsa en 2 de 4
planetas; solo con cúmulos la mitad de la tierra quedaba a 12-13 km de un destino y no a 8 (de ahí el
nivel 3); el presupuesto de mensaje daba por hecho planos a demanda que hoy no existen; la separación
bajó de 45 a 55 km (cumple igual con un tercio menos de sitios); los satélites prueban tres rumbos.

## 6. Fases

Cada fase termina con el árbitro midiendo **el código real** en lugar del simulacro, y con un banco en
el juego con fotos.

**Fase 0 — Cimientos (sin nada visible).** `server/sectores.js`: reparto de sectores, función y dueño
por regla, puro y de la semilla. Lista `planet.cumulos`, ficha ligera, plano a demanda
(`c_sitio_plano` → `s_sitio_plano`). El árbitro cambia el simulacro por `Sectores.genera`.

**Fase 1 — Cúmulos con lo que ya hay (sin kits nuevos).** Cabeceras = aldeas con el kit del bioma a
un 40-60 % del tamaño de un pueblo. Satélites montados con piezas que existen: minería (`hm`), antenas
(`ha`), campamentos (`hc`), ciencia (`hs`), militar (`hv`), ruinas (`ru_`). Radar, mapa F4 y Cuaderno.
Es la fase que quita el vacío; todo lo demás lo enriquece.

**Fase 2 — Función con sentido.** Los ocho arquetipos con sus reglas de colocación. Cada uno con su
`produce`/`consume`. Nombres por función y comarca. Wiki y `server/ajustes/`.

**Fase 3 — Trabajo local.** Tablón de cabecera con encargos de vecinos dentro del cúmulo (speeder o
vuelo corto): llevar repuestos a la bocamina, recoger muestras, reparar una antena, escoltar una
caravana. Contratos por cercanía (D3). Red de caminos y caravanas del cúmulo (D2).

**Fase 4 — Kits nuevos.** Lo que no se puede montar con piezas actuales (ver §7).

**Fase 5 — Dueños.** Cúmulos forajidos lejos de todo (enlaza con bases, emboscadas y piratas en el
aire) y abandonados (enlaza con salvamento y director). Botín y ocupantes según el dueño.

**Fase 6 — Mar y sierra.** Cúmulos flotantes (`pm_`) en sectores de agua; sitios de ladera con
allanado pequeño.

## 7. Kits que hacen falta

Ninguno para las fases 0-3. Para la 4, en este orden:

1. **Kit funcional `fn_`** (~40 piezas, un solo kit con desgaste por bioma como los hitos): castillete
   y cinta de mina, criba, tolva, invernadero, silo, depósito de agua, bomba, secadero, grúa de
   embarcadero, cúpula de observatorio, mástil de sondeo, depósito de combustible, surtidor, taller
   abierto, nave de almacén, valla, portón, garita.
2. **Kit de sueltos `ss_`** (~15 piezas): casa de granja, cobertizo, molino, repetidora, refugio,
   torre meteorológica, venta de camino, pozo, corral.
3. **Kit forajido `fj_`** (~20 piezas): chabolas de chapa, torre de vigía, red de camuflaje,
   desguace, jaula, antena pirata.
4. **Aldea por bioma**: no es un kit, son 2-3 trazados pequeños nuevos en cada generador de pueblo.
