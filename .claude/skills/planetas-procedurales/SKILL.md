---
name: planetas-procedurales
description: Genera o mejora planetas procedurales en Godot 4 con shaders (cuerpo, nubes volumétricas y atmósfera en capas separadas), incluidos planetas aterrizables con ciudades para juegos de naves. Úsala al crear un planeta nuevo, al añadir tipos de mundo (lava, hielo, gaseoso, desértico), al trabajar sobre el relieve, los biomas, las nubes o el halo atmosférico, al tocar cómo vuela o se orienta la nave sobre un planeta, y al evaluar addons de generación planetaria. En este repositorio, léela ANTES de tocar planet_terrain.js, PlanetTerrain.gd, planet_terrain.gdshaderinc, planet_biomes.gdshader, planet_clouds_vol.gdshader, cloud_field.gdshaderinc, PlanetSurface.gd, ShipController.gd o CameraOrbit.gd.
---

# Planetas procedurales en Godot

Todo lo que hay aquí está **verificado en este repositorio**. Cada aviso corresponde a un
fallo que ocurrió de verdad, con su medida. No es teoría.

| Sección | Cuándo leerla |
|---|---|
| Principio central | Siempre |
| ⚠️ La función de terreno es compartida | Antes de tocar la FORMA del planeta |
| El cuerpo: relieve y biomas | Relieve, color, costas, normales |
| La atmósfera | Halo y cielo |
| Las nubes volumétricas | Nubes y sus sombras |
| Las ciudades | Sitios donde aterrizar |
| Coste y rendimiento | Tirones, presupuesto de fotograma |
| La nave sobre el planeta | Actitud, cámara, fluidez |
| Cómo se verifica aquí | **Antes de dar nada por hecho** |

## Principio central

Un planeta no es una esfera con textura. Son **capas separadas**:

1. **Cuerpo** — esfera con shader de terreno (relieve + biomas)
2. **Nubes** — losa entre dos radios, marchada por rayos (volumétrica)
3. **Atmósfera** — esfera aún mayor, shader de dispersión

Los planetas generados solo con ruido en GDScript, sin shader, salen chatos: bandas
de color duras y ningún relieve real. La separación en capas es lo que da relieve con
luz y sombra, nubes que se mueven sobre el suelo y halo atmosférico creíble.

## Escala

Los planetas deben ser coherentes con la escala de la nave y con la distancia de
aterrizaje. Aquí: radio **7000**, relieve de ~260 unidades, atmósfera de 600 sobre el
terreno, techo de vuelo atmosférico 3200. Evitar planetas de juguete cuyo horizonte se
vea a pocos metros.

## ⚠️ Restricción de este repositorio: la función de terreno es compartida

**Esta sección tiene prioridad sobre cualquier recomendación genérica de más abajo.**

En este proyecto el servidor es autoritativo y calcula la colisión del terreno. Por eso
la forma del planeta vive en **una sola función replicada en tres archivos**:

| Archivo | Papel |
|---|---|
| `server/planet_terrain.js` | Colisión y aterrizaje (autoridad) |
| `client/scripts/PlanetTerrain.gd` | Malla del parche de aterrizaje |
| `client/shaders/planet_terrain.gdshaderinc` | Esfera lejana |

Consecuencias que **no** se pueden ignorar:

- **No usar `FastNoiseLite` ni ruido por tabla de hash para la forma del terreno.**
  Los hash enteros no dan bit a bit el mismo resultado en GLSL que en JavaScript, y
  cualquier divergencia hace que la nave aterrice sobre una superficie invisible que
  no coincide con las montañas dibujadas. Ese fallo ya ocurrió en este proyecto.
- La forma solo puede usar `sin`, `cos`, `pow` y `abs`. Para conseguir formas orgánicas
  en vez de franjas periódicas se usa **deformación del dominio** con esas mismas
  funciones, no ruido.
- El ruido por hash **sí** vale para lo que es puramente estético y no afecta a la
  colisión: moteado de superficie, vetas de lava, oleaje, cobertura de nubes.
- Al modificar la función hay que **cambiar los tres archivos a la vez** y verificar
  la paridad numérica antes de dar el trabajo por hecho:

```bash
node -e "const T=require('./server/planet_terrain.js'); console.log(T.planetSurfaceRadius(0,-1,0,7000,3.7,0.30).toFixed(6))"
```

y su equivalente en GDScript con `PlanetTerrain.surface_radius` (banco: `tests/paridad.gd`).
Deben coincidir hasta ~1e-5; la última medida fue **2,1e-5** sobre un radio de 7251. Es una
comprobación de treinta segundos que evita horas de depuración.

Cuando el LOD funde octavas, fúndelas hacia su **media analítica**, no hacia cero: la media
de `pow(abs(sin x), p)` es `Γ((p+1)/2) / (√π · Γ(p/2+1))`. Fundiendo a cero la costa se
desplaza con la distancia.

## El cuerpo: relieve y biomas

### Método

- Relieve por capas: continentes de baja frecuencia, cordilleras, crestas medias y
  dunas. Cada capa con su peso, sumando 1.
- Nivel del mar como parámetro. La superficie posable devuelve `max(terreno, mar)`,
  así se ameriza sobre el agua en vez de hundirse hasta el lecho.
- Color por **rampa continua**, no colores planos: orilla → llanura → estepa →
  desierto → roca → hielo, mezclados con `smoothstep`.
- Los biomas se deciden por **altitud sobre el nivel del mar en unidades del mundo**
  (`(elev - mar) · radio · PT_AMPLITUDE_RATIO`), latitud y pendiente. En unidades
  normalizadas, el mismo número significa alturas distintas según el planeta. La
  pendiente es lo que separa una meseta de un acantilado sin depender de la altura.
- Nivel de detalle: fundir los términos finos hacia su media cuando no caben en un
  píxel o en una celda. Conserva la altura promedio, así que la costa no se mueve.

### Errores pagados

- **`NORMAL` en el fragmento se espera en espacio de vista.** Escribir allí un vector
  en espacio de objeto rompe por completo la iluminación. Se calcula en el vértice.
- **El nivel de detalle de la malla y el del sombreado deben coincidir.** Si el shader
  pinta relieve más fino que el que la geometría representa, aparece un tramado regular.
  Se usa `max(tamaño_pixel, tamaño_celda)` como criterio único.
- **`fwidth` se evalúa por bloques de 2×2 píxeles.** Derivar de él el nivel de detalle
  produce tramado al cruzar los `smoothstep` de bioma. Usar la distancia al fragmento.
- **La elevación para decidir agua/tierra debe calcularse por fragmento.** Interpolada
  entre vértices distantes, la línea de costa sale escalonada.
- **El planeta no debe rotar en el cliente** si el servidor lo trata como estático:
  a 0,3 °/s son ~2200 unidades de desfase por minuto entre lo visible y lo colisionable.
- **El mar no puede salir de restar el nivel del mar a una suma de capas positivas.**
  Si continentes y crestas se suman y el total se compara con el nivel del mar, el agua
  solo aparece donde todas las capas coinciden en su mínimo: salen hilos serpenteando,
  no océanos. Hace falta una **máscara continental** aparte, de dos octavas grandes y con
  contraste (`x*x*(3-2x)` aplicado dos veces), que decida cuenca o plataforma; el relieve
  se atenúa dentro de las cuencas para que una cordillera no levante el fondo por encima
  del agua. Resultado actual: 55 % de océano, mediana de tierra 63 unidades sobre el mar.
- **Deja hueco entre las escalas y el terreno se lee como acuarela.** Entre la cresta de
  380 unidades y las dunas de 86 no había nada, y justo esa banda es la que se ve en
  aproximación. Las longitudes de onda deben cubrir el rango de forma continua.
- **`hash13` se rompe con coordenadas grandes en float32.** Con `p = p*2.03 + vec3(31.7,
  13.1, 57.3)` por octava, la quinta llega a ~1140 y el campo se parte en parches de
  bordes rectos: salto medido de 0.047 entre píxeles contiguos, frente a 0.0008 de la
  misma fórmula en doble precisión. Dos remedios, ambos aplicados: desplazamientos por
  octava pequeños, y envolver el índice de retícula sobre un periodo entero (289) dentro
  del hash. Envolver un **entero** no rompe la continuidad, solo hace el ruido periódico.
- **Nunca hagas que la FRECUENCIA de un ruido dependa de la distancia al fragmento.**
  El tamaño de píxel crece hacia los bordes de la pantalla, así que el dibujo queda atado
  a la cámara y aparece un remolino radial centrado en ella. Se mantiene el tamaño fijo en
  el mundo y se atenúa la **amplitud**, fundiendo hacia la media (`peso_seguro(tam, px)`).
- **La normal de detalle se saca de UNA octava, no de un fbm.** El gradiente va por
  diferencias finitas; si el ruido tiene octavas más finas que el paso, la pendiente sale
  errática y la superficie se cubre de un «pelaje» direccional.
- **Un relieve fino de tamaño fijo cambia de significado con la distancia.** Un bache de
  9 unidades es textura de terreno cuando ocupa 26 píxeles y es grano cuando ocupa 10.
  La intensidad se ata al tamaño **en píxeles**, no a la distancia ni al tamaño de celda.
- **El agua vista de canto necesita Fresnel.** Sin el reflejo del cielo, el horizonte
  marino se dibuja tan oscuro como el mar visto desde arriba: una franja casi negra.
- **El oleaje se define en tamaños fijos del mundo** (`swell_size = 78`, `ripple_size = 13`)
  y su pendiente se divide por el paso de muestreo y se limita (0.85). Sin limitarla, la
  normal del agua se dispara de cerca.
- **Godot no siempre avisa de un error de compilación del shader.** Usar una variable
  antes de declararla dejó el planeta de un blanco liso, sin una sola línea en la consola.
  Se detectó midiendo píxeles (`tests/pixel.gd`). Si un render sale plano, comprueba el
  orden de declaración antes de buscar en otra parte.

### Relieve v2: giroides (TERRAIN_VERSION = 2)

El relieve de continentes ya no es una suma de senos de onda plana (`sin(a·x + b·z)`, que
son familias de crestas rectas y paralelas: de cerca el terreno se leía como una tabla de
lavar). La pieza básica es el **giroide**, `sin x·cos y + sin y·cos z + sin z·cos x`: solo
sin/cos, replicable exacto, sin dirección preferida. Octavas giradas con una rotación
ortonormal fija, una deformación suave del dominio, y tres familias: `colinas` (fbm
suave), `crestas` (`(1 + k − √(g² + k²))²`, sólo donde la máscara `montes` las pone) y
`detalle`. Todo en `_relieve()` de los tres archivos. La máscara continental y el cañón
no cambiaron.

- **Un banco de paridad con seis puntos fijos no ve nada si caen en el mar.** Los de
  `paridad.gd` no cambiaron al tocar las crestas. `server/tests/paridad_puntos.js` +
  `client/tests/paridad_relieve.gd` comparan 2.000 puntos (276 en sierra); desalinear
  `CRESTA_K` sólo en el cliente da 0,80 m y falla. Medido: **0,26 mm** con la misma.
  Los `Vector3` de GDScript son de 32 bits: ése es el suelo del error, no el terreno.
- **Un filo del terreno más estrecho que 2-3 celdas se dibuja como un SERRUCHO** a lo
  largo de toda la sierra cuando cruza la rejilla del parche en diagonal. No es el mapa
  de sombras (se comprobó apagándolas) ni la forma real (el mapa de relieve de la función
  exacta sale limpio). Redondear el filo a secas no bastó. Lo que lo quita: en el LOD, el
  redondeo `k` crece con la celda **a partir de 7 m** (`CRESTA_CELDA_EXACTA`), y la
  variación de la **media** que eso produce se resta con un polinomio ajustado (error
  < 1e-4), o la costa se movería con la distancia. Por debajo de 7 m de celda la malla es
  la función exacta: al posarse coinciden (desvío medido 0,000 m a 2,5 y 6,6 m de celda).
- **En GDScript, la llamada a una función cuesta tanto como el cálculo.** El giroide va
  escrito en línea en `PlanetTerrain._relieve`: de 10,4 a 7,6 µs por punto. Y la malla
  del parche se reparte por filas con `add_group_task`: **~90 ms** por parche de 256² con
  16 núcleos, frente a ~1,5 s en un solo hilo.
- **Cambiar la forma deja viejo lo guardado contra ella.** Las viviendas guardan su cota:
  `Viviendas.reasienta()` la recalcula al arrancar si `casa.terreno !== TERRAIN_VERSION`
  (la casa de prueba habría quedado flotando 24,8 m). Las ciudades se regeneran solas;
  las naves bajo el suelo las levanta el bucle del servidor.
- **La elección de sitio de una ciudad tiene que puntuar la PLATAFORMA**, no sólo la
  ciudad entera: con lomas en todas direcciones una ciudad llana en conjunto caía con la
  pista en plena ladera (cubierta a 70,7 m del suelo del centro).
- **Una siembra más cara necesita más margen de fundido.** El margen usaba 0,9 s fijos
  por lote; con el terreno v2 la siembra tarda 1,2 s a ras de suelo y el borde del lote
  asomaba volando. Ahora usa el tiempo medido (`arb_ms`).

### Relieve v4: carácter por planeta (TERRAIN_VERSION = 4, 8/10/2026)

Hasta la v3 todos los planetas de continentes eran la misma función con las mismas
constantes: la semilla solo desplazaba el dibujo y el jugador veía "planetas iguales que
cambian de color". `caracter(seed)` da a cada uno un arquetipo (colinas, alpino, mesetas,
estratos, mixto) y sus parámetros: cobertura de sierra, afilado (`pot`), cumbres (`alto`),
filo de las crestas, roquedo en escalones, estratos en terrazas, escala horizontal,
deformación de continentes (`warp`), la parte que hereda el relieve (`peine`) y la de las
octavas finas (`micro`). Prototipo y mapas: `tools/relieve_proto/mapas_v4.js` (función real
del servidor, `NEUTRO=1` = la v3) y `hoja2.py`.

- **El carácter sale de un hash de ENTEROS** sobre `round(|seed|·10)`: `Math.imul` en JS,
  producto < 2^59 con máscara en GDScript, `uint` en GLSL. Exacto en las tres, así que no
  viaja por la red ni por uniformes. Las DECISIONES (arquetipo, peldaños) van con el entero
  de 16 bits; en float32 el shader podría caer al otro lado de un umbral.
- **`E` es una constante del lenguaje de shaders de Godot** (el número e): una variable
  local `E` da "Redefinition of 'E'" y el planeta no compila.
- **Las cumbres suben sin mover la costa**: la altura extra solo se suma al relieve por
  encima de `PICO_DESDE`. La elevación ya no se recorta en 1 sino en `H_MAX` (1,9: picos de
  ~600 m, por encima de la losa de nubes). Con `CARACTER_NEUTRO` la v4 da EXACTAMENTE la v3
  recortada en 1 (`server/tests/terreno_v4_neutro.js`).
- **Las estrías diagonales de todos los planetas** venían de la deformación del dominio
  (0,80, la misma en todos): estira el relieve en la dirección del estirón. Los
  continentes la necesitan, el relieve no (`peine` 0,20-0,45). Y el giroide es periódico:
  sus octavas finas dibujan una trama regular; `micro` las tuerce con un campo de 1,7 km.
  Se suaviza, no desaparece del todo.
- **La escala horizontal divide los LOD**: con ondas más cortas, las octavas se funden
  antes (`lod / escala`) y el filo de la cresta usa `onda / escala`.
- **La caché del carácter en GDScript lleva cerrojo**: la malla del parche se arma en
  varios hilos a la vez. Coste por punto: de ~9-12 µs a 12-19 µs (`tests/coste_relieve.gd`).
- Paridad: `paridad_puntos.js` lleva una semilla de cada arquetipo y compara también el
  carácter campo a campo; cambiar `micro` solo en el cliente da 2,56 m y falla.

### Relieve v5: recetas de TrueTERRAIN y surcos por pendiente (TERRAIN_VERSION = 5, 15/10/2026)

Copia de la v4 en `_copias/terreno_v4_2026-10-15/` (los tres archivos). Banco
`server/tests/terreno_v5.js`: la v5 con `erosion = 0` en un planeta que conserva su arquetipo
da EXACTAMENTE la v4, sus parámetros de la v4 no se mueven, reparto ~30 % de los nuevos, y los
surcos sin costuras (pendiente a 2 cm < 8 m/m a lo largo de meridianos).

- **Recetas** (presets multicapa de `blender/true_terrain/core_presets/terrains/multilayers/*.json`,
  leídos capa a capa): dos arquetipos más con sorteo APARTE (`_e(base,13) < TT_PROB`, 30 %),
  así el 70 % conserva su arquetipo de la v4 tal cual. `alienigena` ("Alien Ridges": `torsion` =
  segunda deformación de ~6 km) y `carcavas` ("Hills": ridged invertido = `surcos`, vaguadas en V
  con `_cresta` al revés y el factor dividido por su media para no mover la costa). Columnas
  nuevas: `torsion`, `surcos`, `erosion` (CA_13-15 en GDScript, campos de `PtCar`).
  Con torsión > ~0,8 salen bandas paralelas de 4 km: 0,45-0,75.
- **Surcos por pendiente** (`_surcos`, idea del ruido de erosión de C. John / R. S. Johansen): la
  pendiente sale del relieve GRUESO (`_elevBase(..., FE_GRAD_C, grueso=true)`: sin r3, c3,
  detalle, micro, 2ª red de surcos) y en cada celda de 220 m (y 70 m) un punto al azar —hash de
  ENTEROS, exacto en las tres copias— emite una onda coseno que varía ATRAVESANDO la ladera; 9
  vecinas con núcleo (1-d²)² de radio 1. Triplanar en metros. Profundidad 30 m × erosion × rampa
  de pendiente (0,06-0,35 m/m), solo en tierra. Cada octava se APAGA del todo con la celda
  (`_feFunde`: entera hasta 0,4 L, nada desde 0,8 L), así la esfera lejana no la calcula.
  Paridad 0,000000 m; `FE_ONDAS` 1,6 → 1,61 solo en el cliente da 2,2 m y falla.
- **Errores pagados con los surcos:**
  - La pendiente sacada en una base tangente (la de `terrainSlope`, que cambia de eje en
    |ny| = 0,9) deja una COSTURA recta a 64° de latitud. Se saca con diferencias sobre los tres
    ejes fijos del mundo (Σ a aᵀ = I) y se quita la componente radial: continua en toda la esfera.
  - En las zonas de mezcla del triplanar, la pendiente proyectada en un plano tiende a cero y la
    dirección se da la vuelta: cada plano pesa además por (|G proyectada| / 0,6 |G|)².
  - La torsión de la 2ª octava con la derivada de la 1ª: esa derivada va POR CELDA (~10) y la
    pendiente en m/m (~0,3); sumadas tal cual, la dirección giraba sin control y salían paredes
    de 10 m/m. Se pasa a m/m (× FE_METROS / celda).
  - A 14 m de hondo los surcos estaban en la malla pero no se leían con la luz del juego; a 30 m
    sí. Y los bancos de fotos tienen que mirar la cara AL SOL: a contraluz solo hay ambiente y
    cualquier relieve fino desaparece (`galeria_planetas.gd RELIEVE=1`, `planeta_grande_real.gd
    RELIEVE=1`, ambos con `RELIEVE_SITIOS=<json>` para repetir el sitio con la otra versión).
  - Pueblos de nieve: una pieza sin zócalo flotaba 2,5 m en la ladera más quebrada; ahora toda
    pieza al aire lleva `cim` y se miden las esquinas de la huella (banco `puestos.js`).
- **Coste**: servidor ~12 µs/punto. GDScript ~70-85 µs (v4 ~12-20): la pendiente son 4
  evaluaciones del relieve grueso. Parche real (`coste_parche_real.gd`) ~800 ms frente a 215 ms
  de la v4 (en hilos; el parche viejo sigue en pantalla). Malla sobre el suelo del servidor a
  5-20 m (`parche_sobre_suelo.gd`): 2,8 m (era 2,5).
- **Lo que NO funcionó antes (sello fijo, quitado):** un azulejo erosionado (gotas, `blender/tt_erosion/
  gotas.py` + `sello.py`) sumado encima del relieve se leía como lomas, no como cárcavas: sus surcos
  no siguen la pendiente del monte de debajo. La erosión hidráulica de TrueTERRAIN (`tvfx_tt_Erosion`)
  no vale en automático (pozos de km). La bilineal a mano con `texelFetch` y uniformes globales sí
  daba paridad exacta, por si vuelve a hacer falta una tabla en las tres copias.

### Terreno v6 y rejilla densa del parche (16/10/2026)

- **Surcos por pendiente APAGADOS** (`SURCOS_ACTIVOS`/`PT_SURCOS_ACTIVOS = false`, TERRAIN_VERSION 6). En los
  planetas de 70-100 km peinaban toda ladera cada ~140 m; donde la ladera baja al mar el peine
  dibujaba arcos regulares en la orilla ("las costas estan rotisimas"). Se ve en el mapa de la
  funcion exacta (no es la malla). Ademas `planet_biomes` calculaba `pt_elevation` EXACTA (surcos
  incluidos) en cada vertice de toda malla (`v_elev`, solo lo usa la rejilla de oceano) y dos veces
  por pixel en la espuma: ahora `v_elev` solo en la rejilla de oceano y la espuma con `_lod`.
- **Dientes en la costa con la rejilla uniforme**: los cantiles del roquedo (mesetas) miden ~5 m de
  ancho y 50 m de alto; con celdas de 28 m (85 km a 100 m de altura) y la "celda casi exacta" de 7 m
  en el tercio central, la malla los dibujaba en serrucho. Ninguna resolucion razonable los dibuja
  lejos: subir de 384 a 640 solo estrecha los dientes. Arreglo: (1) rejilla del parche DENSA en el
  centro (`PlanetSurface.PARCHE_K` 2,2, `u = semiancho*sinh(k s)/sinh(k)`; todo lo que lee el parche
  por indice usa `malla_g`/`malla_ginv`: `_muestra_parche`, `arboles_impostor`, `arboles_mascara`, y
  `planet_biomes` saca la celda de cada fragmento con la derivada); 512 vertices en los grandes: ~5 m
  bajo la nave a 20 m de altura, ~10 m a 100 m; sin `_job_celda_cerca`. (2) escalones con su propio
  fundido (`_pesoEscalon`: entero hasta 5 m de celda, nada desde 10; el `_peso` lineal los dejaba a
  medias). Con 7/14 quedaban dientes pequeños a ~1 km; el usuario prefirio 5/10 sabiendo el precio:
  volando a 20 m, a 500-700 m de la nave la malla se separa ~10 m de media de la colision en las
  mesetas (bajo la nave casa). `parche_sobre_suelo.gd` (RADIO=85000 SEMILLA=5.9 MAR=0.426
  DIR=0.769650,-0.081333,0.633264): peor a ras de suelo 21,7 m (antes 29,9; con 7/14, 13,8).
  Parche: ~1,1 s en hilos.
  `SIN_PARCHE_DENSO=1` / `PARCHE_K=` / `RESOLUCION_PARCHE=` comparan.
- Para aislar una malla en `giro_nubes_real`: `OCULTA=SurfacePatch` / `OCULTA=Oceano`.
- **"El terreno se baja y se sube" con la nave posada (27/10/2026).** Dos parches del mismo sitio
  no dibujaban el mismo suelo, y el parche cambiaba de uno a otro según la altura de la cámara:
  - Posado, el semiancho salía del horizonte geométrico (1,2 km). A 1 km ya mandaba la franja del
    borde, que dibuja la esfera lejana: en lomas, 174 m de error.
  - Con la cámara a 70-100 m, el parche pasaba a 4,7 km. Su celda bajo la nave (7,7-9 m) hacía
    que el LOD borrara los escalones de las mesetas, y el suelo dibujado quedaba 26 m bajo el real.
  - Cada cambio de altura de la cámara (cambio de vista, despegar) alternaba los dos parches: 26 m
    bajo la nave y hasta 130 m a 1 km.
  - Arreglo:
    - Semiancho mínimo de 4 km cerca del suelo (`PARCHE_MIN_CERCA`; `SIN_PARCHE_MINIMO=1`).
    - `PARCHE_K` pasa de 2,2 a 3,2 (celda bajo la nave de 4,1 m, escalones enteros).
  - Resultado: posado no se rehace; error 0 m bajo la nave, 8 m a 300 m y 13 m a 1 km.
  - Vuelo a 20 m: de 45 a 50 fps, peor fotograma de 1213 a 51 ms y tirones (>33 ms) de 31 a 16.
    Parado, +0,5 ms de GPU.
  - Banco: `DESIERTO=1 DESIERTO_DIR=<dir> ALTO=12 SCRIPT=relieve_traza VENTANA=1 [MUEVE=1] node
    server/tests/carga_cliente_real.js`. Traza cada rehecho con el error dibujado-exacto a 0, 300,
    1000 y 2500 m; `PARCHE_K=2.2 SIN_PARCHE_MINIMO=1` da el antes. `PUERTO_BANCO=8097` lo deja
    correr con otra partida de prueba abierta.
  - Lo que queda: al bajar desde más de ~110 m, el parche de 9 km encoge a 4 km y bajo la nave
    puede moverse hasta ~26 m en 1,2 s.
- **v7 (16/10/2026): escalones ANCHOS** (`ROQ_TABICA` 0,16 → 0,70, `TERR_TABICA` 0,25 → 0,60, tres copias).
  Lo que de verdad lo arreglo: los cantiles median hasta 10 m/m (50 m en 5 de ancho) y ningun LOD ni
  malla los dibuja; con 0,70 la orilla mas empinada es 2,4 m/m (`costa.js`-style: barrer la orilla con
  la funcion del servidor y medir la pendiente a 2 m). Si un relieve sale en serrucho, mide primero la
  pendiente REAL de la funcion antes de tocar la malla. Ademas: la malla del parche sigue el fondo bajo
  el mar (`FONDO_PARCHE` 80 m, `SIN_FONDO_PARCHE=1`), el parche no pinta agua (`parche_fondo`: el
  oceano es opaco y cubre el parche; `elev = max(elev, v_geo)`) y sus normales salen de la malla
  recortada al mar (si no, dientes oscuros en la arena).
- **Dientes BLANCOS en la orilla** (los que vio el jugador a ras de agua, con la rejilla ya densa): la
  malla esta recortada al nivel del mar y en la orilla sube en triangulos desde la lamina; el
  fragmento decidia agua/tierra con la costa exacta y pintaba de agua (o descartaba) la parte de
  esos triangulos que asoma. Ahora lo que la malla dibuja mas de 0,3 m sobre el mar es tierra
  (`v_geo` en `planet_biomes`; `SIN_COSTA_MALLA=1` compara). Dejar que la malla siga el fondo bajo
  el agua (`FONDO_PARCHE=1`) NO sirvio: costura blanca a lo largo de la orilla. Banco: `BAJA=30
  SITIO=G0_0:planet_G0_0_1:0.769821,-0.072478,0.634132 ALTO=15 ANGULOS=60,90,120 SCRIPT=giro_nubes_real`
  (`BAJA=<m>` inclina la camara hacia abajo).

## La atmósfera

Fresnel sobre una esfera mayor que el cuerpo, con caída suave hacia fuera: el término
de Fresnel es máximo justo en la silueta, así que sin atenuarlo el halo termina en un
corte recto contra el vacío.

- **Una sola densidad no sirve para dentro y para fuera.** La que hace falta para tener
  cielo desde el suelo tiñe el disco entero visto desde órbita (alfa 0.39 de azul aditivo)
  y tapa los continentes. Dos uniformes, y dos topes de opacidad.
- Sobre `cull_front` frente a `cull_back`: `cull_front` permite un solo material que
  funciona visto desde fuera (halo) y desde dentro (cielo). `cull_back` es más simple
  pero desaparece al entrar en la concha, y hay que apagar la capa explícitamente. En
  este repositorio se usa `cull_back` con desvanecimiento por distancia de cámara.

### Modelo físico desde fuera (`fisica`, 8/10/2026)

La vista desde FUERA de la concha es dispersión simple de Rayleigh + Mie + ozono marchada por el
rayo (32 pasos), con la profundidad óptica hacia el sol por la aproximación de Chapman de
Schüler (sin tablas; da también la sombra del planeta). Coste medido: +0,3 ms en órbita, +0,5 a
2400 m. `fisica = false` devuelve el halo pintado (para comparar: `FISICA=0`).
Banco: `ORBITA=1 [FISICA=0] [ATMO='{"brillo_sol":6}'] SALIDA=<dir> RECETAS=... tests/galeria_planetas.gd`
(día, terminador, limbo, contraluz, rasante y justo dentro/fuera de la concha).

- **Parámetros en espesor óptico al cenit, no en metros**, y alturas de escala como fracción del
  grosor de la concha: valen igual a 7 y a 21 km y en la concha fina de un gaseoso.
- **El color de Rayleigh sale de `atmo_color`** (`pow(lineal, 0.55)` ≈ la proporción real
  5,8:13,5:33,1 para el azul de serie). No hace falta tocar la receta para que cada mundo tenga
  su cielo: un cielo ocre da atardeceres azulados solo.
- **Calibrar midiendo el centro del disco.** Con `brillo_sol` 24 el suelo de Iska II pasaba de
  (230,116,62) a (245,224,207): un planeta de leche. 8 (lo actual) lo deja en (232,147,104).
- **La exponencial no llega a cero en la concha**: con H = 0,3 del grosor quedaba un 4 % del aire
  en el borde y el halo, visto rasante desde fuera, acababa en una línea recta. La densidad se
  resta su valor en el tope.
- **Cruzar la concha era un salto** (también con el halo pintado): dentro, cielo blanquecino;
  fuera, halo oscuro. En el 45-97 % superior del grosor (por encima de las nubes) el cielo de
  dentro se funde con el físico, que en el borde coincide con el de fuera. Debajo no cambia nada:
  ahí manda `cp_cielo`, que tiene que casar con la bruma del terreno.
- La franja roja que el halo pintado cruzaba por el disco en el terminador no existe en la
  física; el rojo aparece en el limbo, donde la luz cruza más aire.
- **El aire va en la receta** (`aire: {espesor, aerosoles, ozono}`, rangos por familia en
  `AIRE` de `receta_planeta.js`), con su PROPIO sorteo (`MEZCLA_AIRE`): meterlo en la
  secuencia de siempre habría movido nombre y radio de todos los planetas. Comprobado contra
  seis recetas guardadas de antes: idénticas campo a campo salvo `aire`. El cliente lo lee con
  `ShipController.aire_de(tipo, perfil)`; los planetas a mano usan `AIRE_TIPO`. Bancos:
  `server/tests/receta_planeta.js` (rangos, que se barran, que viaje en `paraCliente`) y
  `tests/perfil_planeta.gd`; fotos con `SIN_AIRE=1` para el antes.
- **`perfil_planeta.gd` daba TODO CORRECTO con la mitad sin comprobar**: un `float(null)` (un
  parámetro sin fijar) cortaba `_comprueba_todo` con un SCRIPT ERROR y el resumen salía igual.
  Ahora exige llegar al final (`_terminado`).

### Cielo FÍSICO desde dentro (13/10/2026, `cp_cielo` en cielo_planeta.gdshaderinc)

`cp_cielo` (cielo, bruma y agua del terreno, nubes, vegetación, impostores) ya no es pintado:
Rayleigh + Mie Cornette-Shanks, masa de aire de Chapman/Schüler, dispersión múltiple por dos
flujos (`1/(1+0,75(1-g)τ)` menos el directo) más el rebote del suelo, cuadratura de
Gauss-Laguerre de 3 nodos en altura (sin bucle de marcha). Ideas de Physical Atmosphere 2
(`blender/Blender - Physical Atmosphere2 v3.0.9`, GPL: solo la física, nada de su código).
Réplica en `tools/cielo_fisico.py`. `SIN_CIELO_FISICO=1` (juego, planet_shots, coste_render)
vuelve al pintado (`cp_cielo_pintado`). El aire llega por `ShipController.aplica_cielo_fisico`
y las listas de copia de PlanetSurface/ImpostoresArboles (`cp_*`).

- **Geometría de la Tierra (R/H 800 y 4000), no la del planeta**: con R/H = 36 el crepúsculo
  duraba hasta 35° bajo el horizonte.
- **Transporte saturado** (`A/Bw · S/τ · (1-e^-τ)`): repartir por capas y aplicar la
  extinción de cada una se comía el azul mirando en horizontal; el horizonte salía tostado
  y, como por debajo del horizonte se usa el valor del horizonte, formaba una franja beige
  de borde recto en vuelo bajo. Se cazó apagando el físico material a material (`CF_SIN`).
- **Nada caro dentro de un bucle de marcha**: el ambiente de las nubes llamaba a `cp_cielo`
  en cada paso; aun con caché costaba +6 ms en órbita. Una vez por píxel: 0.
- `source_color` llega en LINEAL: una réplica que use el sRGB del inspector sale gris.

## Las nubes volumétricas

`planet_clouds_vol.gdshader` marcha el rayo de visión por una losa entre dos radios
(7300–7520) y acumula densidad paso a paso. Tiene espesor, se ilumina por dentro y **se
puede atravesar volando**, así que desapareció la necesidad de disolverla al acercarse.
`planet_clouds.gdshader`, la versión plana, se conserva como alternativa barata: es
cambiar una línea.

**El campo de nubes vive en un include compartido**, `cloud_field.gdshaderinc`, que usan
el shader de nubes y el del terreno (para la sombra). Si cada uno llevase su copia, la
sombra acabaría cayendo donde no hay nube en cuanto alguien retocase la cobertura en un
solo sitio. Es el mismo razonamiento que con el terreno, pero aquí **no** hay paridad con
el servidor que mantener: las nubes son puramente estéticas.

### Coste

RTX 2060 Super a 1280×720, 48 pasos de marchado y 5 de luz:

| Vista | Plana | Volumétrica |
|---|---|---|
| Órbita | 1,49 ms | 3,54 ms |
| 2400 m | 3,78 ms | **5,59 ms** |
| 220 m | 1,52 ms | 3,01 ms |
| Posado | 1,37 ms | 2,09 ms |

Unos 2 ms sobre un presupuesto de 16,67. **Medir el presupuesto antes de empezar**, y
desactivando la sincronía vertical: con ella todo sale a 16,67 ms clavados y la medida
no dice absolutamente nada (`tests/coste_render.gd` ya la desactiva).

### Errores pagados

- **`NoiseTexture3D` genera en un hilo aparte** y devuelve una textura vacía mientras
  tanto. El shader muestreaba antes de tiempo, la densidad salía cero en todas partes y
  no se dibujaba una sola nube. Peor: el coste medido salía *engañosamente bajo*, porque
  el marchado abandonaba en el primer paso. Se usa `Noise.get_image_3d(lado, lado, lado,
  false, true)` + `ImageTexture3D.create(formato, lado, lado, lado, false, imagenes)`,
  que es síncrono y además rápido (37 ms para 64³). Ojo con la firma: `create` toma
  **seis** argumentos y `get_image_3d` **cinco**.
- Aquí **sí** se puede usar `FastNoiseLite`: las nubes no las replica el servidor. Y
  conviene, porque el marchado da decenas de pasos por píxel y un fbm procedural en ese
  bucle costaría un orden de magnitud más.
- **La cobertura tiene que reescalar el ruido, no restarse después.** Con
  `base * gradiente - (1 - cobertura)` hacen falta valores de base altísimos: la media es
  0,54 y el gradiente vertical la baja a ~0,27, así que con cobertura 0,5 el cielo sale
  despejado. Lo correcto es `clamp((base - (1 - cob)) / cob, 0, 1) * gradiente`.
- **La función de fase modula el brillo, no lo sustituye.** Multiplicando la luz solar
  directamente por Henyey-Greenstein, de espaldas al sol el término se anula y las nubes
  salen gris sucio. Una nube iluminada es brillante se mire desde donde se mire; lo que
  cambia es cuánto.
- **La marcha de luz no sabe sola que el sol se ha puesto.** Recorre la nube hacia el sol
  y devuelve «no hay nada que me tape», así que en el lado nocturno las nubes salían
  plenamente iluminadas. Hace falta una puerta por el horizonte local:
  `dia = smoothstep(-0.14, 0.12, dot(normalize(rel_p), to_sun))`, que multiplica al sol y
  también rebaja el ambiente.
- **La cobertura de gran escala va procedural, no por textura.** Una textura 3D de 64
  celdas se repetiría unas setenta veces alrededor del planeta y el patrón se vería desde
  órbita. Cuatro senos deformados no se repiten y cuestan menos que una muestra.
- **La losa de nubes es un ANILLO, y un rayo puede cruzarla dos veces.** Mirando poco
  por debajo de la horizontal, el rayo se hunde bajo la base y, con la curvatura del
  planeta, vuelve a asomar por encima de ella más lejos. Marchando solo el primer tramo,
  el techo de nubes se corta en seco justo en el horizonte de su base: una línea que
  cruza la pantalla con nubes densas encima y cielo despejado debajo. Se marchan los dos
  tramos repartiendo entre ellos el MISMO presupuesto de pasos, así que no cuesta nada
  medible (5,59 → 5,72 ms, dentro del ruido).
- **Dos capas transparentes CONCÉNTRICAS necesitan `render_priority` explícito.** Godot
  ordena lo transparente por la distancia del centro del objeto a la cámara; nubes y
  atmósfera comparten centro, así que empatan y el orden salta con girar la vista 1-2°.
  Con la atmósfera (aditiva) encima, las nubes se lavaban hacia blanco: en Kelrium IV
  (volcánico, nubes de ceniza) la misma nube pasaba de marrón a blanca entre 76° y 77°.
  Nubes con `render_priority = 1` (también en los bancos). No sale siempre: depende del
  desempate de cada arranque. Se caza forzando los dos órdenes (`PRIORIDAD_NUBES=-1/1`
  en `tests/giro_nubes_real.gd`, que va con `SITIO=<sistema>:<planeta>:<nx,ny,nz>` de
  `carga_cliente_real.js` para ponerse en el sitio del jugador). Y antes de culpar al
  glow, resta la foto buena de la mala: si la diferencia es solo la franja de nubes, no
  es un efecto de pantalla.
- **El marchado hay que recortarlo con el búfer de profundidad** (`hint_depth_texture`) o
  las nubes lejanas se dibujan por delante de la montaña que se tiene delante.
- Sin desplazamiento aleatorio por píxel en el primer paso, los pasos del marchado se ven
  como **anillos concéntricos** alrededor de la cámara.
- **`get_image_3d(..., false, true)` NO da ruido sin costura** (el último argumento es
  normalizar). Cada repetición de la textura dejaba un corte recto: desde el aire, rayas
  diagonales cada 1,5 km cruzando las nubes. Se usa `get_seamless_image_3d(l, l, l, false,
  0.1, true)` (14/10/2026).
- **En un gigante, la cobertura por dirección es uniforme en todo lo que se ve.** Su dibujo
  mide un tercio del planeta (cientos de km en uno de 200 km): una alfombra de copos iguales
  hasta el horizonte. `cf_tiempo` añade sistemas de 8-30 km EN METROS (dos muestras grandes
  de la textura de forma) que suben o bajan la cobertura y la altura de la cima: claros,
  bancos y frentes. `CruceNubes.gd` lleva la misma cuenta. Banco: `GRANDE=1
  SCRIPT=planeta_grande_real` (tomas `c_15km` y `d_2400`).
- Para cazar un fallo de nubes hay que **forzar cielo cubierto** (`COBERTURA=0.85`). Con
  la cobertura normal hay claros por todas partes y el defecto no se reproduce.

## Las ciudades: lo discreto no necesita replicarse

Una ciudad **no** es un campo continuo, así que no cae bajo la restricción de la función
de terreno. El servidor las genera una vez (`server/planet_cities.js`), las manda al
cliente en `s_init` / `s_system_changed`, y el cliente dibuja los números que recibe. No
hay función que replicar en tres lenguajes ni paridad que vigilar: la plataforma que se
pisa y la que se ve son la misma porque salen del mismo número.

**El terreno no se aplana bajo la ciudad.** Aplanarlo obligaría a tocar los tres archivos
y a pasarle la lista de ciudades también al shader. En su lugar la ciudad se asienta
sobre una plataforma cuya cubierta está por encima del punto más alto que ocupa —medido
sobre una rejilla, con una holgura mínima verificada de 15,5 unidades— y cuyo faldón baja
por debajo del más bajo.

Una sola función, `getGroundRadius(planeta, nx, ny, nz)`, responde a «qué hay debajo» en
todo el servidor. Cuando `c_land` calculaba su destino con el terreno mientras el bucle de
simulación ya usaba la cubierta, aterrizar sobre una ciudad apuntaba por debajo de la
propia plataforma.

Errores pagados montándolas:

- **Una ciudad se apoya en el relieve; solo se allana la plataforma.** La primera version
  ponia la losa bajo la ciudad entera, y una losa tiene que quedar por encima del punto mas
  alto que cubre: con 900 de radio siempre hay una loma en el borde, asi que las cubiertas
  flotaban entre 49 y 123 unidades sobre el suelo del centro y la ciudad se leia como un
  disco pegado al planeta. Reduciendo la losa a 170 -la pista- la misma cuenta da 22-46, y
  los edificios se colocan cada uno a la cota del terreno que tienen debajo, con un zocalo
  enterrado que tapa el desnivel de la parcela. No hace falta aplanar el terreno.
- **Una losa necesita TALUD, no canto.** Terminada en pared vertical se lee como una moneda
  apoyada de canto sobre la duna. El pie del talud no va a cota fija: sigue al terreno
  angulo a angulo, que es lo unico que hace que la union no se vea.
- **Un contorno circular delata la ciudad como un sello.** Recortar la trama con un radio
  constante se ve desde el aire al instante. Tres senos de periodo distinto sacados de la
  semilla bastan, y de paso cada ciudad tiene su forma.
- **Lo que sigue al terreno hay que seguirlo TODO.** Calles partidas en tramos, farolas
  punto a punto, y los carriles de trafico con un perfil de 24 muestras que se interpola:
  preguntarle al terreno por cada coche y fotograma son casi dos mil evaluaciones por
  fotograma. Y los carriles hay que recortarlos al contorno irregular, o las corrientes de
  luces salen volando sobre terreno vacio.
- **Un banco que mide "esta plana la ciudad" tiene que medir el SUELO, no la geometria.**
  Medir el rango de todos los vertices bajos no detectaba nada -mezclaba zocalos de -26 con
  tejados de +30, y con el terreno forzado a plano seguia dando 56-. Se bina por celdas y
  se toma el MINIMO de cada una. Y el umbral tiene que quedar por encima de la profundidad
  del zocalo, o el banco da por bueno justo el fallo que persigue.
- **En el color de vértice, el alfa no siempre es opacidad.** Aquí codifica cuánta luz
  propia tiene la superficie, y `Color(r,g,b)` pone alfa 1 por defecto: la plataforma
  entera salía encendida como una baliza.
- **Godot toma como cara frontal la de bobinado horario vista desde fuera.** Con el orden
  natural 0-1-2 las cajas quedaban del revés y los edificios eran siluetas negras
  macizas: se veía su interior.
- Para caras planas y duras (cascos, plataformas), `SurfaceTool.set_smooth_group(-1)`.
  Sin eso, las normales se promedian entre caras contiguas y una caja parece hinchada.
- **Ajustar una paleta contra una luz de prueba no sirve.** El banco usaba energía 1.6 y
  ambiente 0.5; el juego usa 2.6 y 0.24. Con esa luz un albedo de 0.40 sale blanco. Los
  bancos copian la iluminación de `scenes/Main.tscn`, no la inventan.
- **Unas ventanas que solo existen como emision desaparecen de dia.** La retícula iba
  multiplicada por el factor de noche, asi que con el sol alto cada torre era un prisma de
  un solo color. El cristal tiene que verse tambien en el ALBEDO -celdas mas oscuras y mas
  frias que el muro-, y las encendidas conviene dejarlas a un 15% de dia en vez de a cero.
- **Un banco de ciudad necesita tomas de cerca de DIA, no solo de noche.** Este tenia
  cuatro nocturnas a pie de calle y ninguna diurna: las de dia miraban desde 2700 de altura,
  donde la ciudad ocupa cuarenta pixeles y una fachada sin ventanas no se distingue de una
  con ellas.
- **Un hash 3D no dibuja ventanas.** El patrón que se ve en una fachada es la sección de
  unos cubos, o sea manchas. Las filas y columnas salen de tomar la coordenada sobre el
  plano de la fachada (triplanar).
- **Un efecto de entrada no es un efecto de estado.** Las chispas de reentrada se emitían
  mientras `isInAtmosphere` fuese cierto, o sea durante todo el vuelo atmosférico y hasta
  posado. Van en el flanco de entrada, con temporizador propio.
- **La rama de inercia del servidor no tenía guarda de aterrizaje.** El descenso fija
  `ship.speed` para su perfil de frenado y esa rama la tomaba como avance: la nave bajaba
  en radio mientras se deslizaba de lado. Medido soltándola sobre una pista, se posaba
  **535 unidades más allá**, fuera de la ciudad entera. Antes de las ciudades el fallo
  existía pero no se notaba, porque se aterrizaba «en algún sitio del planeta».

## Coste y rendimiento

### La malla del parche

Resuelto, pero conviene no deshacerlo por accidente. La construcción costaba **206 ms** a
resolución 128 y corría en el hilo principal: cada recentrado congelaba el juego. Dos
cambios, ambos medidos:

- **La normal se saca de los vecinos de la rejilla, no de `surface_normal_lod`.** Esa
  función evalúa el terreno tres veces más por vértice para sus propias diferencias
  finitas: cuatro evaluaciones en vez de una. Los vecinos ya están calculados y son
  exactamente la superficie que se dibuja, así que la normal además casa mejor con la
  geometría. **206 ms → 57 ms** a resolución 128.
- **La construcción va en `WorkerThreadPool`** y el parche anterior sigue en pantalla
  hasta que el nuevo está listo. Es seguro porque el parche es **solo visual**: la
  colisión la resuelve el servidor con su propia réplica, y nada del cliente lee esa
  malla. Peor paso del hilo principal medido en un descenso con tres reconstrucciones
  reales: **4,3 ms**, que es la subida de la malla a la GPU.

Con eso se pudo pasar a resolución **256**. Importa porque la silueta del horizonte a
baja altura es el polígono de los bordes de celda: su dentado es proporcional al tamaño
de celda, 37 unidades con 128 y 18,5 con 256. El resto lo quita el MSAA, que el proyecto
no tenía activado.

### Popping y tirones (10/10/2026)

Medido con `tests/sembrado_vuelo_bajo.gd` (con ventana imprime el fotograma entero, el
fundido medio y el peor tiempo de cada parte de `update_for_viewer`: `PlanetSurface.perfil`),
`tests/coste_preparacion.gd` (bajada de 6000 m; `PRECALENTAR=1` como en el juego),
`tests/coste_shaders.gd`, `tests/coste_volcado.gd` y `tests/hash_celdas.gd`.

- **El popping de los árboles era el fundido demasiado cerca, no la falta de fundido.** El
  lote tardaba 0,5-1,6 s en UN hilo y `_actualiza_reloj` resta `vel · t_lote` (con un suelo
  de 0,9 s) al radio: volando bajo, el fundido medio quedaba a 115-175 m (mínimo 40). Con la
  siembra en tareas de grupo (`_sem_en_paralelo`, `_fila_arboles`) baja a 0,1-0,3 s y el
  fundido a ~385 m. Ningún banco de «saltos» lo veía: todo entraba fundiéndose, pero a 130 m.
- **Cerca y lejos tienen que ser los MISMOS árboles.** Los cercanos se colocan en la
  retícula de las caras del cubo de los impostores con su mismo `pcg` (portado a GDScript
  con enteros enmascarados a 32 bits: `_pcg`, `_h_celda`; `hash_celdas.gd` lo compara bit a
  bit con la GPU) y las mismas reglas (área de celda, `es_pino`, otoño, tamaño, tinte). La
  especie es la del cartel cuando cabe en el atlas (`_esp_lejos`); las que no, en su
  proporción (`_esp_resto`). La retícula 3D de antes se saltaba nodos y salía al ~0,78 de la
  densidad pedida: al cambiar, +30 % de árboles y +1-2 ms de GPU. `DENSIDAD_ARBOL` (y el
  uniforme `densidad_arboles` de los carteles) lo devuelve a lo de siempre; los arbustos, sin
  cartel, van con `DENSIDAD_ARBUSTO`.
- **Un tope de instancias se aplica por DISTANCIA.** El barrido por filas cortaba al llegar
  a `ARBOL_MAX` y dejaba sin árboles un lado del círculo; ahora la mezcla va por anillos de
  dentro afuera y `_sem_radio_tope` limita el fundido a donde llegó.
- **Un nodo que sale de un lote y vuelve en el siguiente renace desde su visibilidad**
  (`_renace`, inversa de smoothstep); si no, de 0,6 a 0 en un fotograma.
- **Mezclar y empaquetar va en el hilo; el principal solo asigna `multimesh.buffer`.** En
  GDScript, 3 llamadas `set_instance_*` por instancia y rellenar el buffer cuestan lo mismo
  (~6 ms por 13 000); leer `multimesh.buffer` cuesta 0,2 ms (NO es una lectura de la GPU).
  `_mezcla` es pura y recibe la foto de `_actual` al lanzar (copia superficial: los
  diccionarios de `_actual` nunca se modifican, se sustituyen en `_aplica`). La reproyección
  también llega hecha del hilo del parche (`_job_reproy_listo`).
- **Las tareas en grupo con TODOS los núcleos dejan al hilo principal sin núcleo** cuando
  coinciden parche y siembra: pasos de 1 ms tardaban 20-27. `_hilos_grupo` = núcleos − 2. Y
  no se lanza ni se recoge siembra/pasto con un parche en obra (si no, toca reproyectarlo
  en el principal).
- **El primer material de cada shader lo compila: 20-200 ms** (`planet_biomes` 199,
  `fondo_marino` 70, impostores 32; ~850 ms entre todos). Lo hace el autoload
  `Precalentado.gd` en el login, uno por fotograma (no corre con `--script`; `PRECALENTAR=1`
  lo fuerza). Un `StandardMaterial3D` también compila al crearse, y **al soltarse libera su
  shader**: `_crea_multimesh` creaba uno por especie que se sustituía enseguida y cada
  especie recompilaba (~19 ms, dos por especie). Ahora es uno compartido por variante.
- **La vegetación se prepara por pasos al acercarse** (`_prepara_poco_a_poco` desde
  `PREPARA_ALTURA`, 2 ms por fotograma; `_prepara_arboles` termina lo que falte si ya hace
  falta): el glb en un hilo (`VegMallas.precarga_estilizadas`), una especie por paso, los
  seis nodos de impostores de uno en uno y el atlas procesado en un hilo. Medido: el código
  de antes se congelaba **2466 ms** al cruzar los ~2400 m; ahora el peor fotograma es 15,7.
- **Un `print` cuesta ~15 ms con la salida en una tubería**: medir con trazas impresas
  inventó 30 ms que no existían. Se guardan en un array y se imprimen al final.
- **Un shader que no compila no dibuja NADA y el banco de coste sale «más barato».** Un
  uniforme `densidad` chocaba con una variable local de la bruma; las fotos 44-45 salieron
  sin árboles lejanos. Mira la foto y busca `SHADER ERROR` antes de creerte una medida.

## La nave sobre el planeta

Un planeta grande cambia lo que significa «arriba», y de ahí salen fallos que no parecen
gráficos pero lo son.

### Orientación

- **La actitud no se puede armar con ángulos de Euler alrededor del eje Y del mundo.**
  El servidor mide el alabeo contra la vertical **radial**; el cliente lo aplicaba sobre
  una base `Ry(rumbo)·Rx(cabeceo)·Rz(alabeo)`, y esas dos verticales solo coinciden
  volando a lo largo de un meridiano. Medido en vuelo atmosférico: con el servidor
  mandando 0,05° la nave se dibujaba **21,8° escorada**. El error **siempre iba hacia el
  mismo lado** —nunca al contrario— y crece con el rumbo respecto al meridiano: 24° a
  latitud 25 con rumbo 12°, hasta 80° en el ecuador rumbo al este. El piloto la enderezaba
  y volvía a caerse sola. Se arma la base en el mundo: morro, vertical, y el alabeo
  girando esa vertical alrededor del morro.
- **Los ángulos de Euler tampoco pueden representar una nave que conserva su actitud.**
  El servidor solo calculaba `rotZ` cerca de un planeta y fuera lo fijaba a cero, así que
  al quitar el autonivelado la nave se enderezaba sola al salir al espacio. La nave lleva
  una base completa en el servidor: se **publica su vector arriba** (`upX/upY/upZ`) y el
  cliente arma la orientación con él y con el morro. Los ángulos se quedan para las naves
  automáticas, que no llevan base en el servidor.
- **La referencia vertical tiene que usar el MISMO límite que el servidor**, no el de la
  cámara. Copiar la mezcla por altura de `CameraOrbit` (700 unidades de influencia) dejaba
  la vertical al 57 % a 300 de altitud y el error seguía ahí, más pequeño. El servidor mide
  contra la radial mientras `findPlanetWithin(ship, ATMO_CEILING)`, o sea hasta 3200.
- **El cabeceo cosmético mueve el alabeo aparente.** Bajar el morro 4° por gusto con la
  velocidad, girando sobre el eje transversal, cambia el alabeo medido contra el horizonte
  local cuando el morro no va tangente a él: en un caso con el morro 30° alto metía 1,6°.
  Es real, no un fallo, pero un banco que mida actitud tiene que apagarlo (velocidad 0).

### Cámara

- **Las cámaras orbitales deben usar transporte paralelo** al alinear su vertical con
  la del planeta. Reconstruir la base desde un eje fijo del mundo hace que el encuadre
  gire solo alrededor de la nave.
- **`Vector3.slerp` con vectores casi paralelos falla cada fotograma.** Construye su eje
  con el producto vectorial de los dos; casi alineados vale ~1e-8 y al normalizarlo la
  cancelación deja un eje de longitud 0.999 que Godot rechaza con un error por fotograma.
  Es justo el caso normal: la vertical de la cámara siguiendo a la deseada. Se envuelve en
  un `_safe_slerp` que hace `lerp` normalizado por debajo de ese ángulo.
- **Si la nave conserva el alabeo, la cámara tiene que seguirlo.** Forzando su vertical a
  la radial del planeta, el mundo se endereza solo y el encuadre vuelve a su sitio de
  siempre por muy escorada que se deje la nave.
- **El lado de la pantalla no se deduce, se mide.** Con el morro en `+Z` y la cámara de
  persecución detrás, la derecha del mundo es `morro.cross(arriba)`; `arriba.cross(morro)`
  cae a la **izquierda**, y con ese orden un radar sale en espejo y manda al piloto al lado
  contrario. Se comprueba en diez líneas proyectando puntos conocidos con
  `unproject_position` (`tests/lateralidad.gd`, `tests/radar_lados.gd`).
- **Un elemento de interfaz se ancla a sí mismo en `_ready`**, con anclas y desplazamientos
  explícitos. Confiar en que el padre propague un preset dejó el radar fuera de pantalla
  dos veces seguidas (y = −318, luego y = 700).

### Fluidez del movimiento

- **La interpolación entre instantáneas necesita una COLA, no una persecución
  exponencial.** Persiguiendo la última posición conocida, cada paquete que llega tarde o
  pronto se nota como un tirón. Con una cola de posiciones y un avance por tramo
  (`_snap_span` promediado, acelerado a 1,25× si la cola crece y frenado a 0,85× si se
  vacía) la irregularidad medida bajó al **0,3 %**. Dos intentos anteriores la habían
  **empeorado**, a 124 % y 204 %: sin medir, los dos parecían mejoras.
- Sin datos nuevos, **detente en el último punto conocido en vez de extrapolar**. Inventar
  movimiento acaba en una corrección brusca cuando llega el paquete de verdad.
- **El orden de los nodos importa.** La cámara debe actualizarse DESPUÉS de la nave a la
  que sigue, o va un fotograma por detrás: `process_priority = -100` en la nave, `100` en
  la cámara (menor = antes).

### Modelo de vuelo

- **Quitar la asistencia de vuelo tiene una consecuencia física real, no solo de tacto.**
  Sin gravedad ni sustentación, volar «recto» cerca de un planeta es una recta sobre una
  superficie curva: la altura baja sola (a 7000 de radio, ~71 unidades por cada 1000
  recorridos). Y mantener el mando de cabeceo ya no pica: **da vueltas de campana**, porque
  no queda nada que devuelva el morro al horizonte. Cualquier banco que descendiese
  manteniendo el morro abajo deja de funcionar y hay que reescribirlo para apuntar y soltar.
- **Dos animaciones que tiran del mismo valor se reparten la diferencia.** La inclinación
  local al virar y la corrección hacia el alabeo del servidor hacían `lerp` sobre la misma
  variable: con el servidor mandando 25°, el cliente dibujaba 14,29. Una u otra, con un
  `if/else`, nunca las dos.

### IFCS: vuelo semirrealista con predicción (el modelo actual)

El vuelo manual de los jugadores ya no es arcade: es el IFCS de `server/ifcs.js`, seis
grados de libertad con propulsores limitados por eje, gravedad del planeta, aire,
acoplado/desacoplado, modos precisión/SCM/NAV, limitador, crucero, postcombustión,
freno, G-safe, fuerza G sobre el piloto, asistencia de proximidad al suelo y nivelar.
Los NPC siguen con el vuelo antiguo (tienen su propia IA). Las órdenes de cabina entran
todas por `FlightControls.ordena(orden, valor)` → `c_ifcs` → `aplicaOrdenIFCS`, y el
estado vuelve en `world_state.ifcs` (`ShipController.ifcs_estado`,
`_datos_avionica()["ifcs"]`): **la cabina enseña lo que dice el servidor**, no lo que
cree haber pulsado.

- **Copia exacta en el cliente para PREDECIR** (`client/scripts/IFCS.gd`), igual que el
  terreno: números sueltos (Vector3 es de 32 bits), mismo orden de operaciones. Paridad
  medida en 30 s de vuelo al azar: **1e-12 m** (`server/tests/ifcs_paridad.js` +
  `client/tests/ifcs_paridad.gd`). Cambiar una constante en una sola copia hace fallar el
  banco en el primer paso.
- **Sin predicción el morro responde 100-200 ms tarde**: el servidor va a 10 Hz y el
  cliente interpola. `PrediccionVuelo.gd` vuela la nave propia con los mandos del
  fotograma y la corrige contra el servidor buscando en su historial el instante que
  corresponde al último paquete de mandos que el servidor dice haber usado (`ifcs.seq`).
- **Errores pagados montándolo, cada uno medido con el juego real** (`node
  server/tests/ifcs_cliente_real.js`, con `VENTANA=1`):
  - **El servidor aplicaba el último mando a TODO el tick.** Pulsar el gas al final del
    tick daba 0,1 s de aceleración que no ocurrió: correcciones de metros en cada cambio
    de mando. Ahora guarda los paquetes con su hora de llegada y cada subpaso usa el
    vigente en su instante.
  - **En Windows `setInterval(100)` dispara cada ~109 ms** (temporizador de 15,6 ms).
    Integrando 0,1 s fijos por tick la nave volaba un 9 % a cámara lenta y la predicción
    se le adelantaba: 8,8 m de corrección a 170 m/s. El IFCS integra el tiempo REAL
    transcurrido entre ticks.
  - **Comparar con el paso del historial más cercano es un error de redondeo**: a
    170 m/s dos pasos distan 2,8 m. Hay que interpolar entre pasos.
  - **Paso fijo sin interpolar al pintar = tartamudeo**: un fotograma que cae entre dos
    pasos deja la nave quieta y el siguiente la adelanta doble. Se pinta la mezcla de los
    dos últimos pasos.
  - **Esconder la corrección con un decaimiento exponencial es un tirón**: cambia la
    velocidad que se ve de golpe. Un muelle críticamente amortiguado arranca desde
    velocidad cero.
  - **Soltar una tecla 33 ms tarde son 2 m/s de diferencia en desacoplado**: los mandos
    van a 60 Hz y además en el acto cuando cambia una tecla.
  - **En un parón del juego el servidor sigue con el último mando**: la predicción
    integra el hueco con los mandos del fotograma anterior, no con los nuevos.
  - **Los mandos se leen ANTES que la nave** (`process_priority = -200`): con la misma
    prioridad que la nave, la predicción usaba los del fotograma anterior.
  - Resultado, volando libre: corrección media **2 mm**, peor 1,4 cm, ningún reajuste de
    golpe, y la aceleración de lo que se ve no pasa de la de los propulsores.
- **El abajo es el de la nave**: con la nave inclinada, bajar a fondo baja en diagonal y
  al llegar al suelo desliza de lado. Es físicamente correcto; para aterrizar está
  NIVELAR (tecla J), que lleva alas y morro a nivel en los ejes que el piloto no toca.
- **El catálogo de decoración pasa de 100 KB** y el búfer de entrada del websocket de
  Godot es de 64 KB de fábrica: el socket se cerraba con 1009 («Message too big») y el
  juego no llegaba a conectar. `NetworkManager` lo sube a 4 MB.

## Cómo se verifica aquí

### El error que más veces se repitió

**Un banco que pasa no demuestra nada hasta que lo has visto fallar.** Varias veces escribí
una prueba, la vi en verde y estuve a punto de dar por bueno un arreglo que no hacía nada.
El caso más claro: una prueba de retraso de cámara dio `0.00` con el arreglo puesto **y
también sin él**, dos veces seguidas, porque el `_process` del `SceneTree` corre después
que el de los nodos y la nave se añadía antes que la cámara. Solo replicando el orden de
`Main.tscn` y quitando las prioridades apareció el defecto real: **3,57 unidades**.

El procedimiento, siempre:

1. Escribe el banco.
2. **Quita el arreglo** y comprueba que el banco lo detecta con un número claro.
3. Vuelve a ponerlo y comprueba que el número desaparece.

Sin el paso 2 no has probado nada. En esta sesión el paso 2 pilló que la corrección de la
vertical de la nave estaba a medias (43,60 de error) cuando las cifras «parecían» bien.

### Bancos de pruebas

Están en `client/tests/`. El principal es `planet_shots.gd`, con variables de entorno:

```bash
VOLUMETRICAS=1 CIUDADES="<ruta>/ciudades.json" \
  "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
  --script tests/planet_shots.gd
```

| Variable | Efecto |
|---|---|
| `VOLUMETRICAS=1` | Nubes volumétricas en vez de la capa plana |
| `VOLCANICO=1` | Carga Aura IV (semilla 11.9, mar 0.14, lava) |
| `CAPAS=cuerpo` / `CAPAS=nubes` | Aísla capas, para saber cuál falla |
| `COBERTURA=0.85` | Fuerza cielo cubierto |
| `CIUDADES=<json>` | Vuelca las ciudades desde `server/planet_cities.js` |

Otros: `coste_render.gd` (ms por fotograma), `fluidez.gd`, `paridad.gd` (terreno
servidor/cliente), `alabeo_cliente.gd` (actitud contra el horizonte), `vista_alabeo.gd`
(la cámara sigue a la nave), `pixel.gd` (muestrea colores para cazar shaders rotos),
`cabina*.gd`, `estacion.gd`, `radar_*.gd`.

Las capturas salen en
`C:/Users/pedra/AppData/Roaming/Godot/app_userdata/Naves MMO Espacial/shots`.

### Reglas de los bancos

- **Un banco sin ventana no tiene fotogramas de 16 ms.** Todo lo que dependa del tiempo va
  por `delta`, no por fotograma. Un banco que hacía `rumbo += 2.5` por paso pedía miles de
  grados por segundo: el guiñado no alcanzaba, el error de rumbo daba la vuelta entera, el
  signo de la inclinación se invertía sin parar y el banco declaraba «MAL» midiendo su
  propio disparate. Y para que algo converja con `k·delta`, hacen falta **muchos** más
  pasos de los que parece: 300 no bastaron donde 1400 sí.
- **No midas un ángulo local para juzgar uno global.** `rotation_degrees.z` de un pivote es
  relativo a un padre guiñado y solo coincide con el alabeo real en el polo. Por creérselo,
  el banco dio por bueno justo el fallo que perseguía. Se mide contra el horizonte local:
  `atan2(arriba·derecha, arriba·vertical_perpendicular_al_morro)`.
- **No juzgues por la foto lo que puedes medir.** Con el planeta curvado de fondo y la
  cámara picada, el alabeo aparente de la nave engaña. Se imprime el número.
- **El servidor conserva la última entrada recibida hasta que llega otra.** Un banco que
  tomaba la referencia en el mismo tic en que dejaba de mandar alabeo medía un tic de más
  a 115 °/s: 11,5 grados de «deriva» inexistente. Deja tres tics de margen.
- **Un banco copia la iluminación del juego**, no la suya. Ver el apartado de ciudades.
- **Cuidado con las guardas del propio banco.** Una que forzaba la vertical de la cámara
  pisaba la radial y todas las capturas rasantes salían negras: el fallo estaba en el
  instrumento, no en el planeta.

### Trampas del entorno

- **Editando con `python` y `str.replace`, asertar SIEMPRE.** Un `replace` que no encuentra
  su patrón no falla: no hace nada. Pasó en esta sesión: el bloque de descenso de un banco
  no se sustituyó, el banco siguió con el código viejo, la nave estuvo dando vueltas de
  campana durante minutos y busqué la explicación en otro sitio. Y al revés: un ancla que
  aparecía **dos** veces duplicó un bloque de uniformes entero. Cada sustitución lleva su
  `assert s.count(viejo) == 1`.
- **En este entorno, una barra invertida NO sobrevive al heredoc de la shell.**
  Un `\n` dentro del script de Python pasado por `python - <<'EOF'` llega convertido
  en un salto de línea real: parte la cadena de destino, o hace que un ancla no
  encuentre nada y el `replace` no haga nada. Costó cuatro tropiezos en una sola
  sesión —una cadena GDScript rota por la mitad, dos anclas que no casaban—.
  Remedio: **no escribir secuencias de escape**. Usar `chr(10)` para el salto de
  línea y `chr(92)` para la barra, cortar por índices con `str.index` en vez de
  buscar bloques largos, y en GDScript `char(10)` en lugar de `\n`.
- **No canalices la salida del juego por `head`.** El proceso muere por SIGPIPE en cuanto
  se cierra la tubería: maté mi propio cliente. Se escribe a un archivo y luego se lee.
- **Con `--headless` un `MultiMesh` no guarda nada.** El RenderingServer es de pega:
  `get_instance_transform` devuelve la identidad y `get_instance_custom_data` (0,0,0,1)
  para todas las instancias. `sembrado_vuelo_bajo.gd` estuvo meses diciendo «hasta 1
  instancias» porque todas caían en la misma clave. Un banco lee lo sembrado de
  `PlanetSurface._actual[clase]` (xf, nac, muere), la copia que se vuelca al MultiMesh.
- **`/tmp` no significa lo mismo para Git Bash que para Python de Windows.** Edité un
  archivo y ejecuté otro sin darme cuenta. Usa el directorio de trabajo de la sesión.
- **En GDScript los comentarios son `#`, no `//`.** Parece obvio hasta que copias una línea
  de un shader.
- **Reinicia el servidor de Node tras tocarlo.** No recarga solo, y un banco contra el
  servidor viejo mide el código que acabas de cambiar... o eso crees.

### Ciudades de noche

Lecciones de la pasada de aspecto sobre las ciudades:

- **El banco tenía que copiar también el resplandor y la niebla, no solo las luces.**
  `planet_shots.gd` calcaba las tres luces de `Main.tscn` pero no `glow_*` ni
  `volumetric_fog_*`. Sin ellos no se puede juzgar **nada que emita**: el neón salía
  plano y los `FogVolume` locales no se dibujaban en absoluto. Es el mismo error que ya
  costó la paleta de las fachadas, cometido otra vez sobre otra propiedad del entorno.
- **Una niebla que se lee bien de cerca se traga la ciudad de lejos.** Un `FogVolume`
  que envuelve la ciudad entera se atraviesa a lo largo de ~700 unidades desde fuera y
  de ~50 entre torres. Con densidad 0,05 la ciudad era una mancha azul de día y un
  bloque negro de noche, ventanas incluidas. La caja va **baja y fina** (170 de alto
  pegada a la cubierta) y la densidad en 0,008: de canto desde fuera, a lo largo desde
  dentro.
- **Cada clase de luz necesita su propia energía.** Neón, ventanas y balizas salían de
  un `mix` por una energía común: un cian de (0.16, 0.95, 1.0) multiplicado por 3 y
  luego por 2.6 se sale de rango en los tres canales y el resplandor lo devuelve
  **blanco**. Un rótulo de neón blanco no es un rótulo de neón.
- **Subir la altura sin estrechar la planta no da rascacielos.** Da ladrillos de pie.
  Y sin unos pocos hitos que descuellen, doscientas torres de altura parecida se leen
  como un cepillo.
- **Las ventanas van en metros y se ven de cerca.** A 4,5 de lado eran cuadros enormes
  que de cerca parecían pegatinas de papel: 3,0, con el borde suave (`smoothstep`, no
  `step`) y brillo variable por ventana, o de lejos se promedian a un gris uniforme.
- **Una cámara de banco a 150 del centro cae DENTRO de la primera fila de edificios**,
  que empieza en 144. La foto era una ventana gigante blanca, y perseguí un rato ese
  "fallo del modelo" que no existía. Las tomas a ras van dentro de la pista.

### Al triplicar el tamaño

- **Una rejilla de medida con un número fijo de puntos NO se puede escalar con el radio.**
  `surfaceExtremes` medía con 11 puntos por lado: a 300 de radio eso es un paso de 60, a
  900 es de 180, y el terreno asomó 0,05 por encima de una pista. El paso se fija en
  unidades de mundo (`gridSamples(radio, paso)`), y la holgura sube con el tamaño.
- **Comprueba la cubierta con una rejilla distinta de la del generador.** Si el banco usa
  la misma, mide exactamente los mismos puntos y no puede encontrar lo que aquélla se
  saltó. `server/tests/ciudades_cubierta.js` usa 181×181 y otra base tangente.
- **Esparcir edificios no da una ciudad, da un matorral.** Lo que se lee como ciudad —y lo
  que permite volar por dentro— son las calles: una retícula de manzanas con las fachadas
  alineadas al hueco. Además deja sitio natural para el tráfico, las farolas y los bajos
  encendidos.
- **Desde el aire, de un edificio bajo solo se ve el tejado.** Sin luces en las azoteas,
  los barrios de las afueras salían como una retícula de calles alumbradas con manchas
  negras en medio.
- **Un anillo de tráfico sobre una trama rectangular atraviesa las manzanas en diagonal.**
  Las corrientes van por encima de las calles, no en círculos.
- **A partir de cierto tamaño la construcción no cabe en un fotograma.** 106.000 vértices
  cuestan ~92 ms; por cuatro ciudades, un tercio de segundo de tirón al llegar al planeta.
  Va al `WorkerThreadPool` igual que el parche de terreno, y por la misma razón: la ciudad
  es solo visual, lo que se pisa viene del servidor. Deja `custom_aabb` puesto o el motor
  da por vacía la malla que aún no ha llegado.

### Dos que solo se vieron jugando

- **Los patrones de fachada se dibujan en espacio de OBJETO, no de mundo.** Una ciudad
  sobre una esfera se orienta con un plano tangente cualquiera, así que sus paredes no
  están alineadas con los ejes del mundo: tomando la coordenada en el mundo, las filas de
  ventanas caen oblicuas y **todas** salen torcidas. En espacio de objeto los muros son
  planos X o Z por construcción, y la vertical de la ciudad es exactamente +Y.
- **El cliente tiene que dibujar el tamaño que le llegue, no el que espera.** Con manzanas
  fijas de 120 y la exigencia de que la manzana entera cupiera, una ciudad de 300 de radio
  se quedaba sin un solo edificio (corona de 229 a 201) y solo se veían las calles. El
  tamaño de la trama se adapta al radio y la comprobación de cabida es **por parcela**.
  Todo parámetro que venga del servidor necesita un banco con al menos dos valores.

### Lluvia y partículas a escala planetaria

- **Con `local_coords = false` hay que poner `visibility_aabb` a mano.** Las partículas
  viven en el mundo, pero el culling usa la caja del emisor. Con un emisor pegado a la
  cámara y la caja por defecto, no se dibuja **ni una** partícula, y no hay ningún error.
- **`direction` y `gravity` del material van en el espacio del EMISOR.** Si el emisor ya
  está orientado con la vertical local, ponerlos además al vector de mundo aplica la
  orientación dos veces: la lluvia cae de lado y en abanico. Se ve como "llueve poco".
- **La densidad de un efecto de partículas es volumétrica.** Lo que decide si parece un
  aguacero no es el número de gotas sino los m³ por gota; apretar la caja alrededor de la
  cámara y acortar la vida rinde muchísimo más que subir el contador.
- **Un banco de fotos que teletransporta la cámara no puede juzgar partículas en espacio
  de mundo:** cada salto deja atrás lo ya emitido. O se le dan ~130 fotogramas por toma, o
  se mide el efecto aislado.
- **Aísla antes de tunear.** Un banco mínimo (fondo negro, una capa cada vez, contar
  píxeles) contesta en treinta segundos lo que el banco del planeta tarda minutos en no
  contestar: si se ven pocas gotas, dice si hay pocas o si una capa no se dibuja.

### Un caso negativo que pasa por el motivo equivocado no comprueba nada

La lluvia no caía en ninguna ciudad: `get_cities_for_planet()` espera el id de un
**planeta** y se le pasaba el del **jugador** (la llamada estaba copiada de
`configure_as_planet()`, donde el nodo es el planeta). Devolvía lista vacía siempre.

El banco decía TODO CORRECTO. Comprobaba «sin ciudad debajo no llueve» — y pasaba porque
no llovía nunca. Todo efecto condicional necesita su caso **positivo**, con el estado
montado a mano si hace falta. Aquí, además, la pregunta «¿sobre qué ciudad estoy?» ya la
contestaba el servidor en `townCityId`: antes de derivarla en el cliente, mira si el
estado ya la trae.

### Post-procesado en Godot 4

- **El quad de pantalla completa NO se estira escribiendo `POSITION`.** Es el truco que
  todo el mundo recomienda y aquí no dibujaba **nada**: ni con `extra_cull_margin`, ni
  colgado de la cámara, ni con `custom_aabb`, y sin un solo error. Se dimensiona desde
  GDScript al tronco de visión (`2·d·tan(fov/2)`, ancho por relación de aspecto).
- **Marca el material como transparente escribiendo `ALPHA`.** En el pase opaco,
  `hint_screen_texture` llega a medio pintar.
- **`return` dentro de `fragment()` no compila.** Usa una bandera y decide al final.
- **`hint_depth_texture` sólo existe en shaders espaciales**, no en CanvasItem: si el
  efecto necesita profundidad (desenfoque por reproyección), el post va sobre un quad 3D.
- **Fuerza el shader a pintar magenta antes de depurar la lógica.** Tres intentos de
  ajustar coeficientes no sirven de nada si el quad no se está dibujando, y nada te lo
  dice. Es la comprobación de treinta segundos que separa «el efecto está mal» de «el
  efecto no existe».

### Partículas que acompañan al jugador

- **En espacio de mundo, volando se atraviesan y se sale por el otro lado**: el efecto va
  y viene al ritmo al que la cámara adelanta a sus propias partículas. Locales al emisor,
  el campo acompaña — y no gira con la mirada si el emisor se orienta con la vertical del
  planeta y no con la cámara.
- **Esa base necesita transporte paralelo**, igual que la cámara orbital: reconstruirla
  desde un eje fijo del mundo la hace girar sola al moverse, y da un salto de 90° al cruzar
  el umbral donde se cambia de eje de referencia.

### Animaciones importadas de glTF

- **El exportador de Blender saca una animación por objeto, y cada una trae las pistas de
  TODOS los objetos animados** — solo la suya con movimiento, las demás con una pose fija.
  Copiarlas todas a un clip deja varias pistas de rotación por nodo peleándose, y el
  resultado no es ninguna de las poses reales. Quedarse con la primera que tenga todas las
  rutas deja la pieza quieta. Para cada ruta hay que elegir la pista con **más claves**.
- **Comprobar que una animación existe y se reproduce no comprueba nada.** Mide dónde
  acaba la pieza: un tren de aterrizaje extendido tiene que quedar por debajo del casco.
- **Prueba el asset por separado antes de culparlo.** Reproducir las animaciones
  directamente del .glb dijo en treinta segundos que el archivo estaba bien y que el fallo
  estaba en el montaje.

### Cabina

- **Un `StandardMaterial3D` con sombreado normal puede ignorar `vertex_color_use_as_albedo`
  mientras uno `UNSHADED` lo respeta.** La cabina llevaba sus colores de vértice
  (comprobado en el formato de la malla) y aun así salía gris claro. Para descartarlo, tiñe
  el material de rojo: si los colores de vértice contasen, rojo × 0.02 sería casi negro.
- **Para saber qué tapa la vista, apaga una cosa cada vez.** Mirando la foto entera no se
  distingue el salpicadero del morro de la nave; con `SIN_INTERIOR=1` se ve que el casco
  solo ocupaba el 12% y el resto era la propia cabina.
- **Lo que enmarca la vista va en el BORDE del cuadro, no en medio.** Con media apertura
  horizontal de ~51°, un montante a 0.72 del ojo tiene que estar a x≈0.86; a 0.66 caía a
  media pantalla y partía el paisaje en tres.
- **Una cabina se juzga mirando también a los lados.** El banco solo encuadraba al frente
  y los costados eran dos planchas macizas pegadas a la oreja. Antepecho abajo, riel
  arriba, montante fino en medio, y cristal entre ellos.
- **Un panel tumbado no puede emitir por la cara que mira al piloto**: ésa apunta al suelo.
  Las placas de un tablero se apoyan sobre su superficie.

## Ambiente por bioma: el aire tiene el color del sitio

Niebla, particulas y calima que salen del bioma que hay debajo. Como las ciudades y la
lluvia, es **derivado, no replicado**: el bioma se calcula con la funcion de terreno que el
cliente ya tiene y con las mismas reglas de latitud y altura que el shader, asi que el
color del aire coincide con el del suelo sin un solo mensaje nuevo. Si aqui se pone otra
linea de nieve que en `apply_planet_profile`, el aire se vuelve blanco sobre una ladera que
todavia se ve marron.

Errores que se pagaron montandolo:

- **`light_volumetric_fog_energy` es un parametro APARTE de `light_energy`.** `Main.tscn`
  lo baja a 0.5 en la estrella y a 0.3 en el contraluz. Un banco que copie color, energia y
  especular de las luces del juego pero no ese campo ilumina la niebla al DOBLE: la niebla
  del bioma se veia perfecta en las fotos y en la partida no aparecia. La lección de «un
  banco copia la iluminación del juego» hay que aplicarla campo a campo, no de memoria.
- **El criterio para la densidad de una niebla de ambiente es que el RELIEVE se siga
  leyendo.** Corregida la iluminacion del banco, el reajuste se fue al otro extremo y a 50 u
  sobre la nieve la pantalla se volvia blanca. Es ambiente, no un velo: la mitad de aquella
  densidad -0.023 en la nieve- es lo que deja ver las lomas y sigue dando frio.
- **Una capa de niebla que solo dependa de las luces sale gris en este juego.** El entorno
  esta iluminado para el vacio, no para una atmosfera. Un poco de `FogMaterial.emission`
  -sobre el 5% del albedo- devuelve el color sin que la niebla brille en la cara nocturna.
- **Un banco de niebla contra fondo negro no mide nada.** Con el espacio detras, cualquier
  densidad satura: `tests/ambiente_niebla.gd` daba el mismo numero con la densidad buena y
  con la que no se veia en el juego. Hay que ponerle cielo claro, y aun asi solo garantiza
  que la niebla SE DIBUJA y con el color de su bioma; la densidad se ajusta mirando fotos.
- **Para saber si un cambio va «hacia» un color, compara CROMATICIDADES, no direcciones.**
  Exigir que el vector de cambio apunte al color de la niebla solo funciona sobre fondo
  negro: sobre un cielo azul el cambio va del azul al color de la niebla, y no apunta a
  ninguno de los dos. Lo que hay que exigir es que el resultado se PAREZCA mas al color
  objetivo que la imagen de partida, con los colores normalizados.
- **Una niebla local es una CAPA pegada al suelo, no una burbuja alrededor de la camara.**
  Con el `FogVolume` centrado en la camara, a 900 u de altura llenaba el encuadre entero
  -cielo y espacio negro incluidos- de un velo del color del bioma: sobre un desierto salia
  un cielo marron. La caja baja con la altitud, de modo que al subir se queda debajo.
- **La niebla volumetrica del ENTORNO no se puede teñir con el bioma.** Es isotropa, no
  sabe donde esta el suelo, y a media altura se ve contra el vacio. Ademas es la misma que
  usa el espacio profundo: habria que restaurarla al despegar, y cualquier camino que no
  pase por ahi la deja teñida para todo el sistema estelar. El largo alcance se hace con
  `haze_color` del shader de biomas, que si es perspectiva aerea de verdad.
- **Las particulas necesitan un techo de altitud mucho mas bajo que el color.** La calima
  de un desierto se ve desde muy arriba; los granos de arena, no. Con un solo techo volaban
  copos y estrias contra el cielo a 900 u, que es lo que delata que el efecto va pegado a
  la camara y no al suelo.
- **Un `QuadMesh` sin textura de alfa es un CUADRADO.** Copos y gotas de espuma se dibujaban
  literalmente como recuadros blancos de borde recto. Y al corregirlo pasa lo contrario: con
  el nucleo estrecho y la caida al cuadrado la nevada desaparece. Se ajusta mirando, no
  calculando.
- **Estrias alineadas con la velocidad solo valen si el chorro es estrecho.** Aplicadas a la
  espuma, con 46 grados de apertura cada gota apuntaba a un lado y el resultado era un monton
  de palillos cruzados. La espuma se lee por la nube, no por la forma de cada gota.
- **Apagar un emisor no borra sus particulas.** Siguen su vida entera -siete segundos los
  copos- y, al ser locales al emisor, viajan con la camara: en el banco de fotos eso ponia a
  nevar en mitad del desierto. Al forzar el estado hay que hacer `restart()`.
- **El servidor manda `terrainSeed` y `seaLevel` en el estado de cada nave, pero no los
  rellena para una nave de jugador**: llegan a cero. Los datos del planeta se leen del NODO
  del planeta. Con semilla cero el bioma clasificado no es el que se esta dibujando.
- **Una foto de aproximacion a 900 u sale por encima de las nubes.** La losa va de 7300 a
  7520 y el suelo de estos biomas anda por 7160: la toma era un mar de algodon. 250 u.
- **Un banco de fotos de bioma tiene que buscar el sitio, no llevarlo escrito.** Cada mundo
  tiene sus desiertos donde los tiene, y una direccion fija que valga para Jita cae en el
  oceano de Aura. Se barre la esfera exigiendo ademas que el punto este ILUMINADO: una
  niebla naranja fotografiada en la cara nocturna es un rectangulo negro.
- **El ambiente se clasificaba con la ACTITUD de la nave** (`arriba_servidor`), no con la vertical
  del sitio: con la nave inclinada un desierto salia "agua" al 83 % y un volcanico "nieve". Ahora va
  de la camara al centro del planeta (`ShipController.actualiza_ambiente`).
- **La niebla de profundidad del motor NO llega a las rocas ni a la vegetación sembrada**
  (`vegetacion_viento.gdshader`; 10/10/2026). Con `fog_density` ×100 una roca a 30 m conservaba
  todo su relieve y las lejanas quedaban como manchas negras sobre la nieve ya fundida con el cielo.
  Se demostró escondiendo las `Roca*` (con `layers = 0`) y forzando la niebla. Ahora el shader lleva
  la bruma del terreno con `fog_disabled`, como los impostores (`con_bruma`, parámetros copiados
  cada fotograma; `SIN_BRUMA_SEMBRADO=1` para comparar). **Bruma por bioma** (`espeso`/`denso` en
  PALETA, `AmbientePlaneta.espesor()`/`color_denso()`, `SIN_BRUMA_BIOMA=1`): acorta y tiñe esa calima
  (nieve blanca, desierto naranja, lava roja, pantano verde). El terreno reescala la calima al brillo
  de su cielo: lo que se ve es la SATURACION; con colores suaves la lava salia lavanda. NO se espesa la caja de niebla
  volumétrica: sin emisión oscurece, con emisión se tiñe de oliva y deja fantasma la nave a 60 m.
  Banco: `ASENTAR=600 SITIO=... SCRIPT=giro_nubes_real` (sin `ASENTAR` la foto sale antes del suavizado).
- **Un discriminante que no discrimina no es una prueba.** El banco de cableado comprobaba
  que la semilla sale del planeta comparando el bioma en el punto de nieve, y alli las dos
  semillas dan nieve = 1: fallaba por medir donde no hay nada que distinguir. Ahora busca
  por barrido la direccion donde los dos ajustes mas se diferencian.

## Filtros de pantalla: canvas, no un quad en 3D

Un filtro de imagen (lente, aberracion, grano, desenfoque) tiene que ir en un shader
**`canvas_item`** sobre un `ColorRect` en una `CanvasLayer` por debajo de la del HUD, no en
un quad espacial delante de la camara.

- **En un shader ESPACIAL, `hint_screen_texture` NO contiene el pase transparente.** Es una
  copia del buffer tomada antes. Con las capas del planeta eso significa sin atmosfera y
  sin nubes: al encender cualquier filtro el cielo se apagaba y quedaba negro. **No es
  cuestion de orden de dibujado**: se probo con `render_priority = 127` y el cielo seguia
  sin aparecer.
- El unico motivo para haberlo puesto en 3D era leer la textura de PROFUNDIDAD, que solo
  existe alli, para un desenfoque de movimiento por reproyeccion. No compensa: en canvas el
  desenfoque se calcula desde la camara -guiñada, cabeceo, alabeo y avance entre dos
  fotogramas, convertidos a desplazamiento, giro y estiramiento radial en pantalla-. Pierde
  la parallax y gana no romper el cielo.
- Lo mismo vale para cualquier otro efecto que lea la pantalla, como las gotas en la
  cristalera de la cabina: dentro de cada gota se veia un cielo negro.
- **Un banco de filtros necesita objetos TRANSPARENTES, y de la forma correcta.** El de
  este repositorio solo tenia cajas opacas. Al añadirle un velo plano delante seguia
  pasando con el shader roto; hizo falta una CONCHA que envuelva a la camara -la forma que
  tiene la atmosfera- y niebla volumetrica encendida. La reproduccion de referencia es
  `FILTRO=<clave> SOLO=50_agua` en `tests/planet_shots.gd`, que monta el planeta entero.
- **Y hay que dejar asentar la niebla volumetrica antes de medir.** Reproyecta el fotograma
  anterior: con cinco fotogramas la medida venia arrastrada de la toma de antes y la prueba
  fallaba sin que hubiera ningun fallo.

## Árboles de la colección low-poly

Los bosques usan especies de `blender/Low-Poly_Tree_Collection_01_color.blend`, exportadas a
`client/assets/vegetacion/arboles_bosque.glb` (cada una con el pie en el origen y 1 m de alto).
La lista está en `VegetacionMallas.ESPECIES_ARBOL`, y la forma de cada especie la decide la misma
lógica de siempre (`es_pino`). Cada especie tiene su MultiMesh en `_mm_bx` y comparte uno de los
dos materiales de viento. Con `SIN_COLECCION=1` vuelven los árboles de código, para comparar.
Tomas: `SOLO=4 tests/planet_shots.gd` (40 a pie, 41 a 25 m, 42 aérea; buscan el bosque solas).

- **El glb trae UV hacia una paleta, pero el sembrado tiñe por vértice.** `malla_arbol` convierte
  la paleta en color de vértice al cargar (`PALETA_ARBOL`, las mismas muestras que la textura) y
  lleva el follaje al `forest_color` del planeta: gira el tono y escala la saturación y el brillo
  según lo que separa el verde de referencia del de ese planeta. Con la paleta a su brillo
  original, los árboles salían mucho más claros que la mancha de bosque del terreno.
- **El rojo oscurecido, con la calima azul encima, se lee magenta desde el aire.** En el juego
  el rojo de la paleta va como naranja quemado.
- **Una foto en el mismo fotograma de la siembra sale sin los árboles cercanos**: nacen con
  fundido de entrada (0,8 s). Medido: nacimiento 4,0 y reloj 4,0, con un árbol a 4,6 m invisible.
  Pasaba igual con los árboles viejos; `planet_shots.gd` espera ahora 1,1 s después de la siembra.
- Coste medido: el mismo número de árboles y la misma GPU (6–8 ms) que con las mallas de código.

### Árboles estilizados: los DE SERIE desde el 9/10/2026 (`SIN_ESTILIZADOS=1` vuelve a los low-poly)

Del paquete Stylized Tree Generator (`blender/arboles_estilizados.py` → `arboles_estilizados.glb`):
copas de tarjetas con máscara (`usa_hojas` en `vegetacion_viento.gdshader` y en el horneado de
impostores; el tronco va con UV −1 = opaco) y normales ESFÉRICAS de la copa (no se invierten en la
cara trasera, o media copa sale oscura). Cada especie trae `<nombre>_sombra`: los bloques
`opaqueShadows` del paquete encogidos al 0,8 y decimados + el tronco, en un MultiMesh hijo
`SHADOWS_ONLY` que copia el buffer del visible (`_copia_sombra`, también tras `_reproyecta`).
`ESTIL_SOMBRA=hojas` vuelve a la sombra de las tarjetas.

- **Coste medido (`MEDIR=1 SOLO=4`):** low-poly 9,4 / 12,3 ms; estilizados tal cual 22,8 / 36;
  podando al 40 % de tarjetas (×1,45) y decimando el tronco 14,7 / 20,6; con la malla de sombra
  11,0 / 15,7. Las sombras de miles de tarjetas recortadas eran ~40 % del extra.
- **`_crea_multimesh` deja el nodo OCULTO** (`visible = false`; lo enciende quien vuelca). Un hijo
  creado con ella no lo enciende nadie: la sombra no salía y el coste bajaba "de maravilla". Si una
  optimización baja mucho el coste, mira la foto antes de celebrarlo.
- La malla de sombra sin encoger deja la copa DENTRO de su propia sombra.
- **38 especies** (9/10): cada preset del generador con 3 semillas (2 verdes + 1 de otoño),
  el ciprés en dos tonos y 6 abetos de CONOS APILADOS pasados por el generador de arbustos
  (`Stylized Tree Block GN`) más un tronco. El tipo va en el nombre (`estil_<pino|fron|otono>_…`)
  y `VegetacionMallas.especies_estilizadas()` saca la lista del glb, con los tipos intercalados
  (el atlas de impostores solo tiene ~31 casillas). Coste: 10,4 / 15,3 ms.
- **Evaluar el generador en segundo plano tiene tres trampas**, todas con la malla VACÍA y sin
  un error: la colección `STG_Assets` viene EXCLUIDA de la capa de vista (`visible_get()` falso:
  hay que incluir los `layer_collection`); el generador devuelve INSTANCIAS (hace falta un
  modificador con `Realize Instances` detrás); y los bloques de sombra solo salen con
  «Cast Shadows». Entradas por `mod.properties.inputs.<id>.value` (5.2), buscando el id por nombre.
- Algunas semillas dan un tronco casi pelado: se reintenta hasta 350 tarjetas de hoja. Y un
  tronco de 8 caras decimado al 25 % se queda en una astilla inclinada: solo se decima si pasa
  de 64 caras. `hash()` de Python cambia en cada proceso: para variaciones estables, `zlib.crc32`.
- **Arbustos** (tipo `arbusto`, 6 versiones de los dos del paquete, sin podar): lista aparte
  `_clases_arbusto` (no van a los impostores), sembrados en los puntos de la retícula de árboles
  donde NO salió árbol (`_elige_arbusto`: borde del bosque, sotobosque y algo de pasto húmedo),
  con tope propio `ARBUSTO_MAX`. El speeder los prefiere rodear y su radio duro es 0 (+0,8 m de
  `_aparta`). `planet_shots` los cuenta: con la primera probabilidad salían 163 por 2.307 árboles
  y no se veía ninguno; ahora ~300 a pie y ~900 en vuelo. Coste total: 10,75 / 15,7 ms.
- **Las COMARCAS tenían sus propios árboles de código (low-poly)** y el usuario los seguía viendo
  en un planeta generado con comarcas (35 % de las recetas templadas): cambiar los bosques no los
  tocaba. Ahora `_comarca_especies` / `COMARCA_ESTIL` sustituyen piruleta (frondosos), acacia,
  baobab y sauce por especies de tipo `comarca` (`_clases_comarca`), hechas en Blender DEFORMANDO
  presets (`deforma`: copa aplastada en sombrilla, tronco de botella, hojas que caen). Setas y
  cactus siguen con su malla. Banco: `tests/comarcas_shots.gd` (`SIN_ESTILIZADOS=1` el antes).
- **Al deformar, nada puede bajar del pie del tronco**: el árbol se normaliza por su punto más
  bajo, así que unas hojas de sauce caídas por debajo dejaban el tronco en el aire y las hojas
  enterradas. La caída se comprime por debajo del 30 % de la altura. Y engordar un tronco
  escalando desde el eje alarga también las RAMAS: se engorda una cantidad fija.

## Árboles lejanos: impostores colocados en la GPU

`ImpostoresArboles.gd` + `arboles_impostor.gdshader` + `arboles_mascara.gdshader` +
`bosque_mascara.gdshaderinc`. Los árboles de verdad llegan a ~350 m; de ahí a 1,8 km, un cartel
de dos triángulos con la foto de su especie. La CPU no hace nada por árbol:

- **Dónde**: retícula fija del mundo sobre las caras de un cubo (proyección tangente). Cada
  celda pertenece a UNA cara, y hay un nodo por cara que toque el anillo (hasta tres), así que
  cruzar una arista no mueve nada. El contenido de una celda depende solo de la celda (hash
  entero `pcg`).
- **Si hay árbol**: una máscara de 1024² horneada por un SubViewport 2D **una vez por parche**
  con la cuenta de bosque del terreno (la de Bosques.gd/planet_biomes). **A qué altura**: la
  malla del parche como textura RGBAF (normal + radio), que el hilo del parche ya arma.
- **Fotos**: horneadas al cargar el planeta (SubViewport ortográfico, color de vértice y
  normal), con las mallas ya teñidas al `forest_color`. Más allá de 800 m, grupos de cuatro
  árboles en celdas de 12 m (segundo nivel).
- Bancos: `SOLO=4 MEDIR=1 tests/planet_shots.gd` (tomas 43-45, coste medio de 100
  fotogramas; `SIN_IMPOSTORES=1` para el antes) y `tests/lejanos_vuelo.gd` (con ventana: vuela
  y mide saltos). `IMPOSTORES_DEPURA=1..8` y `IMPOSTORES_SOLOS=1` (ver el shader y PlanetSurface).
- Coste medido (RTX 2060 S, 1280×720): **+0,05 a +0,4 ms**.

Errores pagados:

- **El coste estaba en lanzar vértices, no en calcularlos.** Primera versión: +1,1 a +5,6 ms.
  Con la máscara de bosque evaluada en el vértice, cada vértice de cada cartel repetía ~120
  hashes; horneada por parche bajó a +0,5–1,7. El resto eran vértices vacíos: un modo que
  descarta en la primera línea (`depura 6`) costaba 0,68 de 1,1 ms. Lo que lo bajó: rejilla
  ajustada al anillo de cada fotograma, un MultiMesh por cara con su rectángulo
  (`visible_instance_count`), descartar bloques fuera del círculo sin hash, el radio
  HORIZONTAL según la altura (desde 1200 m nada a menos de 1200 m está en el anillo) y grupos
  lejos. Mídelo separando: coste fijo (6), vértices (5) y completo.
- **Un `Packed*Array` sacado de un diccionario es una COPIA.**
  `(listas[tipo] as PackedInt32Array).append(i)` no hacía nada: todas las listas de especies
  salían vacías, el shader descartaba todos los árboles y durante horas medí el coste de
  impostores que no se dibujaban. Se cazó con `IMPOSTORES_SOLOS=1` (solo impostores, de
  cerca): no salía ninguno. Usa `Array` y convierte al final.
- **Bruma dos veces.** El terreno lleva `fog_disabled` y su propia perspectiva aérea; el
  impostor copiaba esa bruma y además recibía la niebla volumétrica del motor: bosques lejanos
  pálidos y azulados sobre una mancha oscura. Con `fog_disabled` casan con el terreno.
- **El banco de vuelo medía su propia cámara.** Siguiendo el relieve, la cámara cabeceaba de
  golpe en cada loma: toda la franja de árboles se movía 45 px en un fotograma y salían
  «saltos» del 150-330 %. A radio constante: 11-27 % en el vuelo bueno. Ante un pico, guarda
  los dos fotogramas y haz el XOR antes de culpar al código.
- **La cobertura total no ve árboles que cambian de sitio**: es igual en media. Hace falta
  cuánto del dibujo cambia, relativo a lo que hay. Roturas comprobadas: borde sin suavizar y
  contenido de la celda atado a la cámara dan MAL (2 de 3 vuelos; la subida apenas tiene
  árboles en pantalla). Quitar el fundido entre niveles NO lo detecta.
- **Sin esperar a la máscara no se rompe nada**: el SubViewport se dibuja antes que la pantalla
  en el mismo fotograma. La espera de dos fotogramas es prudencia, no un arreglo medido.

## Meter un modelo externo en el mundo del juego

Lo aprendido montando el hangar de las ciudades, que vale para cualquier `.glb` que venga
de fuera:

- **Mide el modelo ANTES de decidir como montarlo.** 6.584 triangulos no son nada; las
  **375 mallas** si, porque son 375 llamadas de dibujo. Eso, y no el numero de vertices, es
  lo que decide si puede estar siempre en el mundo o hay que cargarlo por cercania.
- **La escala del modelo no es la escala de la escena.** El hangar esta hecho a escala de
  nave -31 de lado para una nave de 7-, pero la ciudad tiene 900 de radio y torres de 300:
  a tamaño natural el pozo se leia como una alcantarilla. Se compara contra lo que hay
  alrededor, no contra la nave.
- **Dos superficies grandes a la misma cota dan destellos de profundidad.** El techo del
  hangar y la cubierta de la ciudad, ambos planos a y=0, llenaban la pista de parpadeos. Se
  hunde el modelo unas decimas.
- **Un interior cerrado no recibe las luces de la escena.** Las tres direccionales iluminan
  el planeta desde fuera; dentro no entra ninguna y la bahia salia negra. Hace falta luz
  propia, y hay que SUBIRLA al escalar: la caida de una omni va con el cuadrado de la
  distancia, asi que en una bahia 2,5 veces mayor la misma luz llega seis veces mas floja a
  las paredes. Alargar el alcance no basta.
- **El alcance de una luz no lo estira la escala del nodo padre**, aunque si mueva su
  posicion. Hay que multiplicarlo a mano.
- **`queue_free()` no sirve para limpiar un modelo recien instanciado.** El borrado es
  diferido, asi que quien mire el arbol en el mismo fotograma se encuentra todo todavia
  puesto. Y para quitar colisiones conviene quitar las FORMAS y desconectar los cuerpos, no
  liberar los cuerpos: un `StaticBody3D` de glTF puede tener mallas colgando.
- **Todo lo que dependa de la escala hay que escribirlo EN FUNCION de ella.** Las camaras
  de los bancos y los umbrales escritos a pelo se quedaron dentro de una pared al pasar el
  hangar de 1 a 2,5, y las fotos salian negras sin que hubiera nada roto.
- **Una animacion de maquina puede derivarse del estado que ya se replica.** El ascensor
  sale de `isLanded` + `landedCityId`, y la nave baja con el mediante un desfase puramente
  VISUAL sobre la posicion del servidor. Asi la maquina no toca la autoridad: si el ascensor
  fallara, aterrizar seguiria funcionando igual.
- **Comprobar que la plataforma "ha bajado" mirando un numero derivado no prueba nada.** El
  banco compara ademas la posicion REAL del nodo entre antes y despues; con solo el numero,
  romper el movimiento pasaba la prueba.

## Caminar dentro de algo que esta sobre una esfera

- **La base local de una ciudad de este repositorio es ZURDA.** Se arma como
  `Basis(der, arriba, arriba.cross(der))` y su determinante es -1. Para dibujar da igual,
  pero una transformada especular **invierte las normales de una malla de colision**: el
  suelo pasa a comportarse como un techo. El sintoma no se parece en nada a la causa -el
  personaje atraviesa el suelo, se queda encajado y deja de moverse en horizontal, con
  `is_on_floor()` diciendo que si y sin un solo error por consola-. Al hornear colision hay
  que enderezar la base Y invertir el bobinado de cada triangulo si el determinante es
  negativo.
- **No dejes colision concava bajo un nodo escalado.** Se hornea a espacio de mundo con la
  escala aplicada a los vertices y se cuelga de un nodo sin escala.
- **Los margenes de fisica de Godot estan pensados para metros.** `safe_margin` y
  `floor_snap_length` hay que subirlos si el mundo esta escalado, o la capsula acaba
  hundida en el suelo y sin poder moverse.
- **Una capsula no sube escalones.** Solo remonta lo que le cabe por su curva inferior.
  Para un escalon mayor que el radio hace falta hacerlo a mano: `test_move` hacia arriba
  para ver si hay hueco y `test_move` hacia delante desde alli; solo si las dos pasan se
  sube. Asi no se puede colar a traves de una pared de verdad.
- **La gravedad no es -Y.** Se la da quien monta el sitio, y el personaje separa su
  velocidad en la parte del plano -que manda el jugador- y la vertical -que manda la
  gravedad-, con `up_direction` puesto. Un personaje que de por hecho el +Y funciona en una
  ciudad del polo y se cae al vacio en todas las demas.
- **Un banco de personaje tiene que probar VARIAS verticales.** Con una sola, y ademas la
  comoda, todo lo anterior pasa desapercibido.
- **Y tiene que CAMINAR, no teletransportar.** Colocar la capsula ya dentro de una pared no
  prueba que la pared pare a nadie; hace falta una entrada de pruebas en el personaje que
  sustituya al teclado, porque un banco no lo tiene.

- **Todo lo que se entierre bajo la cubierta de una ciudad choca con el relieve.** El
  terreno no se aplana debajo, y la cubierta solo va 14 unidades sobre el punto más alto
  de la plataforma. Un hangar enterrado 34 quedaba cortado en canal por la loma que tenía
  debajo, en las cuatro ciudades. No se arregla subiendo la cubierta —eso devuelve la
  ciudad a flotar— ni tocando la función de terreno, que está replicada: se recorta la
  **malla del parche**, que es puramente visual, y el recorte se funde a cero justo en el
  pie del talud. Más allá se abre una rendija por debajo del faldón y se ve el interior
  desde fuera.
- **Una colisión horneada que después se mueve tiene que recordar en qué estado se horneó.**
  La plataforma del ascensor se desplazaba dando por hecho que el horneado la pilló abajo;
  en el juego el hangar se monta con ella arriba, y la losa invisible acababa 33 unidades
  por encima de la que se dibuja. El caso que se probaba —montar abajo y subir— era justo
  el que no ocurre nunca.
- **Una guarda escrita como `no A y no B y no C` acepta con que falle una sola.** La de
  desembarcar rechazaba solo si no estabas posado *y* no tenías ciudad posada *y* no tenías
  ciudad debajo; volando sobre una ciudad, la tercera bastaba para colarse. Cuando la
  condición real es una sola cosa —«hay que estar posado»—, escríbela así: sumar términos
  «por si acaso» no endurece una guarda, la ablanda.
- **Antes de arreglar lo nuevo, comprueba que el jugador está usando lo nuevo.** El piloto
  aparecía en la calle atravesando el hangar, y el hangar no tenía nada roto: había dos
  desembarcos a pie, el antiguo colocaba al piloto a la cota del terreno —44 unidades por
  debajo de la cubierta— y la tecla que anuncia la interfaz llamaba a ese. Dos caminos para
  la misma acción que se comportan distinto es una trampa que se paga entera.
- **Un instrumento con el signo cambiado se ve perfecto en una captura.** El horizonte
  artificial, el rumbo y el alabeo se pueden invertir sin que nada falle: hay que fijar el
  convenio contra el que ya usa el servidor y comprobarlo con números, en varios puntos de
  la esfera. En el polo, «arriba del mundo» y «arriba del planeta» coinciden, así que un
  instrumento mal atado acierta allí y miente en todo lo demás.
- **Hay decisiones de diseño que ninguna prueba de unidad puede ver.** Cada función de la
  economía estaba bien y el juego no tenía economía: un viaje de quince minutos compraba la
  progresión entera. Cuando el equilibrio importa, hay que escribir un banco que lo diga en
  las unidades del jugador —cuántos viajes cuesta la primera mejora, si reparar duele— y no
  solo que las funciones devuelvan lo que devuelven.
- **Un aviso sobre algo que no se puede encontrar no es una función, es un mensaje.** El
  sistema de eventos funcionaba y el titular llegaba, pero el sitio estaba a decenas de
  kilómetros y el radar alcanza nueve: para el jugador, nada. La posición la pone el
  servidor y va en el aviso; el cliente solo la dibuja.
- **En el espacio no hay norte: pasa los ejes de la vista sueltos.** Una cámara mira hacia
  su −Z y una nave hacia su +Z. Una función que recibe «la base» sin decir cuál acaba
  pintando la flecha justo al revés, y eso no falla, solo manda al piloto al lado contrario.
- **`queue_free` no borra hasta el final del fotograma.** Una lista que se reconstruye con
  cada paquete del servidor —diez veces por segundo— se apila sobre sí misma si solo se
  liberan los hijos: hay que descolgarlos antes.
- **Un efecto temporal se deriva del tiempo, no se aplica y se deshace.** Si «expirar» es
  una tarea de limpieza, un reinicio a mitad la pierde y el mundo se queda con el efecto
  pegado para siempre. Con `fuerza(evento, ahora)` no hay nada que deshacer, y caerse en el
  peor momento es inofensivo. Mismo principio que la lluvia o el ascensor del hangar.
- **Un banco que lee la configuración guardada del jugador falla en su máquina y no en la
  tuya.** Los de cabina cargaban el asiento acomodado; hay que ponerlo a cero antes de
  medir. Esto es la otra cara de no escribir en `user://`: tampoco hay que depender de lo
  que haya escrito el jugador.
- **Un banco que escribe en `user://` envenena a los demás.** El del asiento de la cabina
  guardaba su posición en disco, y a partir de ahí todos los bancos de cabina arrancaban
  con el ojo corrido: uno de actitud empezó a fallar por 0,198 sin que nadie hubiera tocado
  la actitud. Lo que persiste debe hacerlo solo por el camino que usa el jugador de verdad
  —el manejador de teclado—, no por la costura que los bancos llaman.
- **Un control deshabilitado no debe existir para el puntero.** No basta con dibujarlo
  tenue e ignorar la pulsación: si no entra en la lista de pulsables, no hay forma de que
  la interfaz ofrezca algo que el servidor va a rechazar. Y la lista se rellena al
  **dibujar**, para que lo que se ve y lo que se puede pulsar no sean dos listas distintas.
- **Inclinar un panel hacia el jugador lo hunde en su propio soporte.** Al girar una
  pantalla apoyada en un tablero, la mitad que se acerca al ojo baja por debajo de la tapa
  y la tapa la oculta — y en una captura tomada de frente al tablero no se nota. Hay que
  subirla, y lo que baja no sale de una fórmula con el alto: si el ojo está además a un
  lado, el panel tuerce en las dos direcciones a la vez. Se miden las cuatro esquinas.
- **Una pantalla decorativa es peor que una pantalla apagada**, porque el piloto se la cree.
  Si un dato no existe, el hueco se deja vacío.
- **Un efecto de cámara con ganancias absolutas se satura o no se nota.** El movimiento de
  cabeza compartido entre la nave (acelera a 120 u/s²) y el piloto a pie (25) solo funciona
  con la entrada **normalizada a la maniobra plena de cada uno**; con ganancias en unidades
  del mundo, o la nave vive pegada al tope o el piloto no mueve la cabeza.
- **Un `lerp(x, objetivo, k*delta)` depende de los fotogramas por segundo.** Para inercia
  visual, muelle de segundo orden integrado con Euler semi-implícito: se comporta igual a
  30 y a 144 fps, y además se pasa un poco y vuelve, que es lo que hace que se lea como
  masa y no como arrastre. Se comprueba corriendo la misma maniobra a dos cadencias.
- **Ojo con las velocidades que la física fija y cancela cada fotograma.** El empujoncito
  contra el suelo de un `CharacterBody3D` parado es, derivado, una aceleración constante
  hacia abajo: cualquier efecto que lea aceleraciones se queda pegado a su tope estando
  quieto.
- **Para que algo suba o baje despacio, el servidor tiene que RETENER el estado, no
  animarlo el cliente.** Salir del hangar quitando `isLanded` ponía la nave en la pista en
  un fotograma. La solución no es interpolar en el cliente: es que el servidor la mantenga
  posada mientras dura la maniobra y la suelte cuando ya está donde va a estar. El desfase
  visual que ya existía para bajar sirve tal cual para subir.
- **Cuando una duración se duplica entre cliente y servidor, dale margen al lado que
  suelta.** La retención del servidor son 5,4 s contra los 5,0 del ascensor del cliente. Si
  fuese justa, cualquier desfase soltaría la nave a medio camino y volvería el salto.
- **Un banco que solo prueba el eje de avance no prueba ningún signo.** El de caminar
  usaba siempre `mando = (0, 1)` —la única entrada cuyo signo no puede estar equivocado— y
  no vio que la D llevaba a la izquierda ni que el ratón giraba al revés. Los ejes
  laterales y el giro de vista hay que probarlos contra la base del propio personaje: «a la
  derecha» depende de hacia dónde se mire.
- **Todo lo que cuelga de la cámara ignora los techos.** La lluvia, la ventisca y la
  calima se anclan a la cámara para que acompañen al jugador, y eso significa que entran
  con él en cualquier interior. Bajo la cubierta de una ciudad hay que apagarlas
  explícitamente, con un fundido: cortarlas de golpe al cruzar el brocal se lee como un
  fallo. Y la medida va sobre la cámara, no sobre la nave — mirar el pozo desde fuera es
  seguir a la intemperie.
- **Un banco que depende de un autoload que se conecta solo no es un banco.** El del
  desembarco pasaba o fallaba según si había un servidor levantado: `s_init` pisaba el id
  de jugador que el banco había puesto. Lo que el banco necesite de un autoload vivo, que
  lo fije cada fotograma.
- **La actitud de la nave vive en dos sitios y hay que tocar los dos.** El vector `up` +
  `heading` manda en vuelo manual; los ángulos rotX/rotY/rotZ mandan en automático. El
  aterrizaje enderezaba solo los ángulos: la nave bajaba recta y daba un tirón al posarse,
  justo cuando el control vuelve a manual. Cualquier cosa que corrija la orientación tiene
  que escribir las dos representaciones con el mismo valor.
- **`rotX = 0` no es «morro a ras de suelo», es «morro horizontal en el mundo».** En un
  punto cualquiera de la esfera un rumbo horizontal tiene componente vertical en
  coordenadas del mundo. Llevar el ángulo a cero solo acierta en el polo — y un banco que
  pruebe únicamente ahí da verde con el código roto.
- **La nave no está nivelada cuando se posa.** La actitud se conserva en la que se la
  deje, así que lo normal es quedarse con unos grados de inclinación. Cualquier
  desplazamiento vertical que se le aplique tiene que ir por el eje del sitio —la vertical
  del hangar, la del planeta—, nunca por el «arriba» de la nave: con doce grados, bajar 33
  unidades la corría 6,8 de lado sobre una plataforma de 12,3 de radio.
- **Una foto que coloca el objeto por construcción no juzga nada.** El banco del hangar
  plantaba la nave centrada sobre la plataforma con una línea propia, así que salía
  perfecta con cualquier código, incluido el que la deslizaba. Las fotos de revisión tienen
  que hacer la misma cuenta que el juego.
- **Una foto sin una medida al lado no es una prueba.** La toma del interior del hangar
  enseñaba el terreno cruzando la bahía desde el primer día. Estaba mirada y no vista.

## Verificación final

Un planeta no está terminado hasta haberlo visto **desde órbita, en aproximación y
posado**. Los defectos son distintos en cada distancia: el tramado solo aparece de
lejos, las normales ruidosas solo de cerca. Renderizar y mirar, no suponer.

Y **mándale las capturas al usuario**: sigue el trabajo desde el móvil y una descripción
no vale. Si hay un antes y un después, en una sola imagen rotulada.

## Addons de referencia

Útiles como referencia teórica y para proyectos **sin** servidor autoritativo. En este
repositorio no sirven como base directa, porque ninguno replica su función de terreno
en el servidor.

| Recurso | Aporte |
|---|---|
| [3D Planet Generator](https://godotengine.org/asset-library/asset/1615) | Tres shaders separados y 7 tipos de mundo de ejemplo |
| [Hoimar/Planet-Generator](https://github.com/Hoimar/Planet-Generator) | Terreno con LOD pensado para naves que aterrizan |
| [Zylann/godot_atmosphere_shader](https://github.com/Zylann/godot_atmosphere_shader) | Atmósfera standalone, se añade como hijo |
| [cuberact/godot-cuberact-planet-chunked-lod](https://github.com/cuberact/godot-cuberact-planet-chunked-lod) | Chunked LOD y el patrón `cull_front` |
| Coding Adventure: Atmosphere (Sebastian Lague) | Modelo físico de dispersión detrás de los anteriores |

## Variedad de mundos

Un solo shader con **perfiles de parámetros por tipo**, no un shader por tipo. Cada
perfil define paleta, nivel del mar, actividad volcánica, línea de nieve y color de
atmósfera. Aquí se implementa en `apply_planet_profile()` de `ShipController.gd`.

### Planetas generados por semilla (receta)

`server/receta_planeta.js`: `receta(semilla)` da familia, variante, forma, paleta, cielo y
nubes. En `SOLAR_SYSTEMS` basta `receta: <semilla>`; `expande()` completa la definicion
al arrancar y el perfil viaja en `planetCities` (fijo, NO en el tick). En el cliente,
todo lo que pinte o clasifique el planeta pasa por `ShipController.paleta()/cielo()/
nubes()/linea_nieve()/paleta_ambiente()` (y sus estaticas `*_de`, que usa la galeria),
nunca por `planet_type`. Bancos: `receta_planeta.js`, `receta_en_juego.js`,
`tests/perfil_planeta.gd`, `tests/galeria_planetas.gd` y
`GENERADO=1 SCRIPT=planeta_generado_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`
(`GENERADO=mano`: mismas tomas en Jita Prime, para comparar).

- **El aire de un bioma no se gira por tono.** Girar la niebla lo que giro el suelo dio
  niebla amarilla sobre bosque rosa. Se conserva el desfase de CROMATICIDAD diseñado entre
  niebla y suelo (`AmbientePlaneta.deriva_paleta`); con la paleta de serie sale PALETA exacta.
- **La calima no sigue al cielo:** es un tinte respecto a `HAZE_NEUTRO`, y el shader ya pone
  el cielo del planeta. Moverla con el cielo lo aplicaria dos veces.
- **Las comarcas traen paleta fija:** en un exotico pintaban pasto verde. Los exoticos no las llevan.
- **Otro planeta grande en el cielo:** a 60 km, Rens VI (21 km) tapaba 40° del cielo. Que quede
  en ~11-15° de radio. Y nada a mas de ~58 km del origen: sin origen flotante, por encima de
  65,5 km el float de 32 bits pasa a pasos de 7,8 mm.
- **En una galeria, el sol del banco viene del norte:** buscar el sitio lejos de los polos, o
  todo templado parece helado.
- **El sol del banco de fotos NO es el del juego.** `planet_shots.gd`/`galeria_planetas.gd`
  usan la rotacion (-35, 28, 0); el juego, la `StarLight` de `Main.tscn` (hacia el sol =
  su +Z, (-0,302, 0,822, -0,483): alto sobre el norte). Un lanzador que elige "un sitio de
  dia" con el vector copiado del banco lo pone de noche. Leerlo de `Main.tscn`
  (`server/tests/jugar_generado_real.js`, `haciaElSol`).

### Estado del mar por viento (8/10/2026)

`OlasMar.gd` es la fuente: viento U del reloj del sistema (ventanas de 20 min, 8 % temporal de
17-25 m/s, igual para todos sin red), espectro JONSWAP con fetch del planeta (80-250 km x radio/7000)
integrado por bandas, y las amplitudes van al shader como uniforme `mar_amp[10]` (`OlasMar.aplica`,
cada fotograma desde `PlanetSurface._actualiza_mar` y en `apply_planet_profile`). Longitudes,
desvios y `CHOP` estan en las dos copias: `tests/olas_espectro.gd` compara las constantes del shader
con las de OlasMar, la Hs con JONSWAP, los bucles de Gerstner y los saltos de viento. Bancos de
fotos: `MAR_VIENTO=<m/s> OLAS_T=<s> MAR=1 SOLO=9_tarde tests/planet_shots.gd`.

- **El horizonte manda sobre el espectro.** A 7 km de radio, desde 2 m se ve a 170 m: las olas de
  500 m de un temporal oceanico (Pierson-Moskowitz) salian como una loma lisa. Mar limitado por
  fetch: picos de 30-140 m. Si algun dia hay planetas mucho mayores, el fetch ya crece con el radio.
- **`dot(wp, tangente_local)` vale ~0 en toda la esfera** (wp es radial). Usado como coordenada de un
  ruido, el ruido solo ve el desplazamiento de Gerstner: manchas que van y vienen con el tiempo
  (salia un velo blanco solo en ciertos instantes). Coordenadas con ejes FIJOS; para algo alineado
  con el viento, la "longitud" alrededor de su eje llevada a un circulo de radio R (sin costura).
- **Godot no admite valor por defecto en un array de uniformes** ("Setting default values to uniform
  arrays is not supported"): todo material que lo use tiene que recibirlo, bancos incluidos.
- **Un efecto que depende del reloj se juzga con el reloj fijo** (`OLAS_T`): con el reloj libre cada
  ejecucion fotografiaba otro instante y un defecto aparecia y desaparecia sin tocar nada.
- Coste: +0,4 ms en la toma mas cara de `coste_render.gd`, nada en orbita ni posado.
- **El color del agua no se juzga solo en `planet_shots.gd`.** Calibrado alli a mediodia, en el sitio
  real del jugador (sol bajo) el mar salia gris azulado: el agua solo recibia sol directo y el ambiente
  del juego, flojo porque esta pensado para el espacio. Ocultar atmosfera, niebla o nubes, o quitar el
  reflejo, no cambiaba nada; lo que faltaba era la luz del cielo que sale del agua con su color
  (`mar_luz_cielo`, emision de dia). Calibrar con `SITIO=... SCRIPT=giro_nubes_real` ademas del banco.

### Mar de los planetas grandes (14/10/2026)

Ideas del addon Physical Open Waters (`blender/physical-open-waters`, solo ideas, no su codigo):
- **Fetch sin tope** por encima de 21 km; JONSWAP con fetch como mucho el de pleno desarrollo
  (~17000 U^2/g) y gamma de 3,3 a 1 con la madurez del mar: sin eso Rens VI daba mas ola que un
  oceano de verdad y el gigante menos que Rens VI. A 200 km con 24 m/s, Hs ~11,6 m.
- **Rotura por fondo** (`OlasMar.rompe`, `mar_rompe` en el shader, vertex y fragment):
  Hs <= 0,55 x fondo. Es lo que deja la orilla tranquila con temporal oceanico mar adentro.
- **Olas mas largas** con el radio: `OlasMar.escala` (1 hasta 21 km, 2 en los gigantes) ->
  uniforme `mar_escala`; la mas larga del mar de viento y las de fondo x escala, la de 4 m igual.
- **Origen local del mar** (`mar_origen`, `mar_fase0[10]`, `mar_q`): a 200 km, en float32 el
  avance del reloj por fotograma en los rizos era MENOR que el paso minimo de la coordenada: el
  agua parecia quieta. Todo el ruido y las fases del agua se cuentan desde un punto junto a la
  camara (redondeado a 256 m: exacto en float); la fase en el origen la pone `OlasMar.aplica` en
  doble; el ruido reduce el origen con mod 289 (hash13 es periodico). `SIN_ORIGEN_MAR=1` compara.
  Todo ruido NUEVO del agua que dependa del tiempo tiene que pasar por `mar_q(wpl, s)`.
- Banco: `GRANDE=1 GRANDE_DIR=0.34148,0.73707,-0.58320 ALTO=60 MAR_VIENTO=15 OLAS_T=40
  SCRIPT=mar_grande_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`
  (hoja `mar.png`; `MOVIMIENTO=1` sin OLAS_T mide la diferencia entre fotogramas: Brumal 11,8 a
  3 m frente a 9,0 sin origen; Jita, con `MAR=1 PLANETA_ID=planet_jita_1`, 5,0). Las tomas van
  400 m de lado de la nave: aunque se oculte, su interior echa sombra en el agua.

### Formas especiales del terreno (TERRAIN_VERSION 3)

Por rangos del `seed`, preguntando SIEMPRE a `forma(seed)` (nunca `seed >= 1000`: con varias
bases eso tomaba el hielo por un cañon, y lo cazaron dos bancos):
`[1000,2000)` cañon v2 (gargantas ANCHAS de fondo plano y paredes en terrazas — estrecharlas
las convertia en rayas vistas desde el aire), `[2000,3000)` hielo (placas con tres redes de
grietas; las que bajan del mar son canales), `[3000,4000)` archipielago (mascara de islas +
`_relieve`), `[4000,5000)` gas (esfera lisa en la capa de nubes, `GAS_CAPA`). Las tres copias
llevan una funcion por forma con el tamaño de celda `c` (c = 0, exacta). Para iterar una
forma sin Godot: mapas de sombreado en node (trozos de 20/6/1,5 km — uno de 60 km le da varias
vueltas a un planeta de 7 km y sale una estrella falsa en el centro).

- **La esfera lejana NO se pinta dentro del parche** (`parche_medio` en `planet_biomes`,
  `PlanetSurface._recorta_esfera`). Sus vertices llevan la altura suavizada a su celda
  (TAU·R/384: 230 m a 14 km) y en un cañon eso rellena las gargantas hacia la media: su
  malla quedaba decenas de metros por encima del suelo exacto y el hundimiento de 35 m no
  la tapaba. Se veia como una losa con textura de terreno cruzando el cielo y la nave
  posada (Kalu V: hasta el 41 % de la imagen). Banco: `EN_MANDOS=1 SITIO=... ALTO=60
  SCRIPT=asiento_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`
  (aterriza con [L], mide la panza y fotografia con y sin esfera).
- **El borde del parche contra la esfera recortada** (19-20/10/2026, Zielpha VI, 70 km). Dos fallos:
  hundida 35 m, mas alla del parche todo quedaba mas bajo (canto de meseta en el horizonte); y donde la
  esfera queda POR ENCIMA del borde (en una vaguada sus triangulos de 1,1 km pasan decenas de metros
  sobre el terreno), por la rendija se veia el CIELO: una raya azul clara siguiendo el cuadrado del
  parche, que parece un lago. Sale sobre todo A PIE en una loma: el parche se dimensiona con la altura
  sobre el SUELO (3 m → ~800 m de semiancho) y desde la cima se ve mucho mas alla. Para saber que
  pinta una raya, `OCULTA=SurfacePatch`: si en su lugar queda cielo, es un hueco, no agua.
  Arreglo: en la franja del borde la malla pasa a la superficie que DIBUJA la esfera
  (`PlanetSurface._esfera_en`: el triangulo de SphereMesh que contiene la direccion, con la topologia
  de `SphereMesh::create_mesh_array`, y su normal de vertice interpolada), el sombreado a su nivel de
  detalle (`borde_celda_esfera`), y la esfera se hunde 4 m. La franja mide `BORDE_METROS` (1,5 km,
  entre 0,45 y 0,8 del semiancho): en 150 m la diferencia era una pared oscura a contraluz. Ajustar la
  franja a la FUNCION a la celda de la esfera no basta (lo que se ve son sus triangulos planos).
  +5-15 % de construccion. `SIN_BORDE_ESFERA=1` / `BORDE_DESDE=` comparan; fotos:
  `SITIO=... ALTO=3 CAM_ALTO=3 BAJA=60 SCRIPT=giro_nubes_real` (CAM_ALTO: altura de la camara).
- **Para quitar la esfera o el parche en un banco, `layers = 0`, no `visible = false`:**
  `PlanetSurface.update_for_viewer` vuelve a poner los dos visibles CADA fotograma. La
  primera version del banco "escondia" la esfera, salian fotos identicas y daba por
  inocente justo a la culpable.
- **La paridad se mide contra la entrada redondeada a 32 bits.** En la pared de una grieta
  (116 m en 30) el redondeo del `Vector3` de GDScript solo ya da 5 mm. `paridad_puntos.js`
  guarda tambien el radio con `Math.fround` de la direccion; contra ese, las cinco formas dan
  0,000000 m, y el error frente al exacto se imprime aparte.
- **El grano con senos da moare** (rayas paralelas a 1,5 km): giroides.
- **Gigante gaseoso:** sin puestos/yacimientos/casas. Su esfera se dibuja en `radio_gas(R)`
  (la capa de nubes, GAS_CAPA en el terreno) y su atmosfera es una concha FINA (x1,035): la de
  un rocoso lo metia en una bola de cristal. `planet_gas.gdshader`: bandas con rotacion
  diferencial, tormentas, y "copos" a escala de decenas de metros o de cerca se lee como plastico.
- **Se baja por las nubes** (`server/gas.js`, 4/10/2026): el suelo de un gaseoso NO es la capa
  sino un fondo de presion 1600 m por debajo (`Gas.radioFondo`). Esta en `getGroundRadius`
  (server.js) y en `PrediccionVuelo._suelo` (`GAS_PROF_FONDO`), y tambien en `CameraOrbit._suelo_cam`
  y `AvisosVuelo`: todo lo que preguntaba al terreno por el suelo paraba en la capa (la camara no
  entraba con la nave). La funcion de terreno NO cambio (GAS_CAPA sigue siendo la capa que se ve).
  En el bucle (bloque 4b) la altitud publicada, la atmosfera y el bioma se miden contra la CAPA
  (`altVista`); solo el contacto usa el fondo. Bloque 4d: sifon (modulo `sifon`) y presion
  (modulo `casco_presion`, dano a blindaje y casco, nunca al escudo). Dentro, la niebla es
  `GasInterior.gd` + `gas_interior.gdshader`: concha `cull_front` SIN prueba de profundidad que
  lee el buffer de profundidad (tiene que pintar encima de la nave); solo se enciende con la
  camara dentro, o tapa el planeta entero. Apaga la StarLight con la profundidad y la devuelve.
- **Refinerias flotantes** (`planet_cities.generateGaseras`): 2-3 "ciudades" `flotante`, papel
  `gasera` (fuera de ROLE_ORDER: meterlo moveria todos los papeles), cubierta 240 m sobre las
  nubes. Para el servidor son ciudades normales (torre, hangar, mercado); `findPlanetToLand` y el
  posado solo admiten el gaseoso sobre una de ellas (fuera se hundiria hasta el fondo). Las dibuja
  `PlanetCity._construye_gasera` (torno, tanques, antorchas, sifones colgando). Bancos:
  `node server/tests/gas.js`, `gas_en_juego.js` y, con fotos, `SITIO=G-3_-1:planet_G-3_-1_1:0.09816,0.427143,-0.89884
  ALTO=420 MODULOS='{"sifon":1}' PLANETA=planet_G-3_-1_1 GASERA=planet_G-3_-1_1_city_1 SCRIPT=gas_real
  VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js` (hoja `gas.png`).
  El piloto del banco arranca DE PIE dentro de la nave (`isOnFoot`): una guarda `!isOnFoot` en el
  bloque de gas lo dejaba sin presion ni sifon, y el banco lo cazo.
- **Añadir un caso a una receta sin mover las demas:** el gaseoso sale de un sorteo APARTE
  (otra secuencia mezclada de la semilla). Meterlo como una familia mas habria cambiado el
  reparto de todas las semillas, Luuman V incluido.

### La galaxia (server/galaxia.js) y el salto [F4]

Rejilla infinita de celdas de 1 año luz; estrella o no por celda, y todo su sistema sale de
la semilla de la galaxia + coordenadas. Los cuatro sistemas a mano son el NUCLEO (celdas
fijas). Un sistema generado se CARGA al ir (`cargaSistema` en server.js: entra en
`SOLAR_SYSTEMS` y desde ahi el bucle, el combate y los contratos lo tratan como a uno mas) y
NO se descarga: se apunta en `data/galaxia.json` y se recarga al arrancar, porque fichas,
contratos, cajas y casas pueden apuntar a el. El salto (`juego/salto.js`): 4 años luz, 6 s
de carga, se aborta si baja a la atmosfera, se posa, se aparca o recibe daño.

- **Colocacion:** toda superficie+concha por debajo de 64 km del origen (precision), la
  estacion fuera de toda atmosfera, y ningun planeta de mas de 20 grados en el cielo de otro.
  Se busca por tanteo y siempre queda al menos uno.
- **Generaciones (14/10/2026):** `definicion(id, gen)`. La 2 añade planetas GIGANTES (60-200 km,
  `sorteoGigante`, mezcla 3 aparte) en ~8 % de los sistemas; el gigante va primero con el suelo
  9-39 km bajo la estacion (`concha(R)` = la cota con tope de `ShipController.capa`), los demas
  solo si caben a menos de 150 km (casi nunca). Nunca donde la gen. 1 tiene gaseoso (el mapa de
  gasolineras no cambia). La 3 (la actual) usa el mismo sorteo con probabilidad 1: todo sistema
  nuevo con un rocoso de forma normal y sin gaseoso lleva gigante (`sorteoGigante(e, gen)`; lo
  que ya lo tenia en la 2 sale igual). `data/galaxia.json` guarda `generacion` por visitado; sin campo = 1.
  Bancos: `galaxia_visitados.js` (foto de la gen. 1 en `tests/datos/`, campo a campo),
  `GIGANTE=1 galaxia_cliente_real.js`. **Un banco con carpeta de datos nueva genera en la gen.
  actual**: para el, G-3_-1 tiene un gigante y no el gaseoso del juego (`galaxia_en_juego.js` lo
  pagó); pasa la generacion explicita.
- **La mezcla de coordenadas tiene que ser en SECUENCIA**, no XOR de x*A con y*B: con XOR
  daba el mismo sistema en celdas opuestas (184 repetidos de 1.128). Lo cazo un listado.
- **Lo que cachea "todos los sistemas" hay que invalidarlo al cargar uno:** el tablon de
  contratos y el catalogo del mundo se calculaban una vez al arrancar.
- **Saltar exige estar a los mandos** (`isParked` = el piloto camina por dentro, o acoplado).
  En el juego real el piloto arranca de pie dentro de su nave: un banco que manda solo
  `c_board` deja el interior montado con el piloto sentado, y tras el salto ese interior
  mira una nave liberada (un error por fotograma). Sentarse por el camino del juego:
  `interior._sale_de_nave(); interior._undock_and_return_to_space()`.
- **Tras posarse el piloto ya esta DENTRO de su nave.** [H] ahi es volver a los mandos (y
  MainManager descarta esa pulsacion para no bajarle a la vez); a tierra se sale por la
  escotilla con [E] (`_near_salida_interior` + `_on_pilot_interact`).

- **Todo nodo que lance tareas al `WorkerThreadPool` espera las suyas en `_exit_tree`.**
  `PlanetCity` no lo hacia: liberar una ciudad con su malla a medias (al cambiar de sistema,
  o al cerrar el juego nada mas entrar) hacia que Godot reventara al salir, 0xC0000005 y sin
  un mensaje, DESPUES de que el banco dijera TODO CORRECTO. Se acoto con
  `SCRIPT=_salida_minima ESPERA_FOTOGRAMAS=<n> node server/tests/carga_cliente_real.js`
  (Main, entrar, salir): solo revento saliendo en el primer segundo. Un banco que pasa pero
  sale con error no es un banco que pasa: los lanzadores imprimen el estado de Godot.

Bancos: `node server/tests/galaxia.js` (puro), `galaxia_en_juego.js` (tres arranques: salto,
recarga, gaseoso), `VENTANA=1 FOTOS=<dir> node server/tests/galaxia_cliente_real.js` (F4,
clic, salto, gaseoso montado) y `jugar_generado_real.js` (aterrizar en Luuman V, escotilla,
caminar). Ojo: esos lanzadores pintan primero toda la salida estandar y luego la de errores:
el orden de los `SCRIPT ERROR` no dice cuando pasaron, y filtran las lineas por prefijo (un
`print` de depuracion tiene que empezar por dos espacios para verse).

### Comarcas (biomas extra) y planetas de otro radio

Rens VI es la prueba de tamaño: radio **21000** (el triple) y las comarcas de
`BiomasExtra.gd` (sabana, pantano, pradera, setas y aurora), activadas con
`biomasExtra: true` en la entidad del servidor. Son Voronoi sobre la esfera con el borde
fundido; la MISMA cuenta vive en `shaders/biomas_extra.gdshaderinc` (color del suelo) y en
`BiomasExtra.gd` (niebla, cielo, motas y siembra). Son solo visuales: no hay paridad con el
servidor. Bancos: `tests/comarcas_shots.gd` (`SIN_EXTRA=1` para el antes) y
`tests/comarcas_reparto.gd` (cuánta tierra tiene cada comarca).

- **Un planeta mayor es el mismo planeta ampliado**: el relieve escala con el radio
  (`AMPLITUDE_RATIO`, `DOMAIN`), así que los umbrales de bioma en metros dejaban casi todo el
  continente en la roca. El shader los mide con `bioma_escala = 7000/radio`, y
  `Ambiente.clasifica` y el sembrado hacen lo mismo. Nubes, atmósfera y esfera lejana salen
  de `escala_planeta()`: había cinco números escritos para 7000.
- **Por encima de 21 km el planeta ya NO es el mismo ampliado** (13-14/10/2026, Brumal Magna,
  200 km, sistema `Brumal`). Todo lo vertical se queda como en Rens VI y solo crece lo horizontal:
  - `RELIEVE_RADIO` / `escalaRelieve` (tres copias): el relieve se muestrea `R/21000` veces más
    denso; la máscara continental no cambia. Por eso la elevación lleva el RADIO
    (`planetElevation`/`elevation`/`pt_elevation`): toda llamada nueva tiene que pasarlo.
  - `amplitud(R)` = `min(R, 21000)·AMPLITUDE_RATIO`. TODA cuenta de metros con la elevación pasa
    por ahí (~45 sitios: mar, profundidad, fondo marino, bioma_escala…). Con la amplitud
    proporcional, en Brumal el mar quedaba 3,2 km sobre el radio nominal y todo lo que mide la
    altura desde el radio se equivocaba en km: `LuzSitio` daba `cerca=0` a ras de suelo, sin luz
    ambiente, y la niebla del bioma dejaba NEGRAS ciudades, árboles y rocas (el terreno no, que
    lleva su bruma). Se cazó quitando capa a capa (`EXPERIMENTO=1` en `planeta_grande_real.gd`).
  - `ShipController.capa(cota_7000)`: nubes, concha de atmósfera y su suelo, con el mismo tope
    (atmósfera de 2,85 km = 1,4 % del radio, como la Tierra). El fetch del oleaje ya NO lleva tope (ver "Mar de los planetas grandes").
  - La esfera lejana de un planeta grande NO proyecta sombra (no fue la causa de lo negro, pero
    cientos de km de emisor estiran el rango del mapa de sombras).
  - Viaje: curvatura LARGA (`warpLargo`, `bucle.js`: v = (falta − 3 km)·0,1) y a CIUDADES
    (`c_warp_to` con `ciudad:<id>`, filas en el panel de navegación solo para planetas grandes);
    el rodeo usa como suelo el aire más alto (relieve máx. + ATMO_CEILING) y acorta el paso para
    que la cuerda no se hunda más de 300 m. 441 km en 81 s.
  - Bancos: `paridad_puntos.js` cruza 7, 21 y 200 km (con el Godot doble se compara contra el
    radio exacto: 0,000000 m); `node server/tests/grande_curvatura.js` (puerta, curvatura a
    ciudad, negativa en el aire, aterrizar); `GRANDE=1 SCRIPT=planeta_grande_real VENTANA=1
    FOTOS=<dir> node server/tests/carga_cliente_real.js` (`GRANDE=rens` compara con Rens VI) y
    `GRANDE=1 VENTANA=1 FOTOS=<dir> node server/tests/jugar_generado_real.js` (posarse, escotilla,
    caminar). Un banco que elige "tierra" con la elevación SIN radio cae en el mar.
  - **El parche de un gigante es mas basto a ras de suelo** (14/10/2026, Toros I, 190 km: "atravieso
    el suelo, sobre todo cerca del agua"). Llega al horizonte, asi que a 20 m de altura mide 3,6 km
    de semiancho y con 256 vertices las celdas eran de 28 m (6 en uno de 7 km). Con esa celda el
    nivel de detalle rellenaba calas y hondonadas: la malla quedaba hasta 19,8 m POR ENCIMA del
    suelo del servidor (junto al agua, una playa dibujada donde el servidor tiene mar) y la nave y
    la camara se metian dentro. Arreglo: en los gigantes 384 vertices por lado
    (`RESOLUCION_GRANDE`, 0,57 s en hilo y 10 ms al recoger) y celda casi exacta en el tercio
    central (`_celda_vertice`, uniformes `celda_cerca`/`cerca_*` para que el agua/tierra por
    fragmento use la misma celda). Peor caso a 5-20 m: 2,5 m (0,6 en 7 y 21 km). Banco:
    `godot --headless --path client --script tests/parche_sobre_suelo.gd` (`SIN_CELDA_CERCA=1
    RESOLUCION_PARCHE=256` da el antes; `RADIO=`, `DIR=`).
  - Pendiente: cañón e hielo siguen escalando con el radio; solo 4 ciudades para un planeta así.
- **Comarcas grandes caen enteras en el mar.** Con 26 centros (unos 15 km en Rens VI) la sabana
  y el pantano se quedaban con un 2,5 % de tierra cada uno. Con 48 todos tienen la suya.
- **La nieve tapa lo que se pinte antes que ella.** Las dunas de la aurora iban en el color de
  la tierra baja y la nieve de latitud alta lo cubría todo: un blanco liso. Su sombra va
  después de la nieve.
- **Cintas anchas abiertas en arco no se leen como sauce sino como paneles.** Copa oscura y
  lianas finas casi a plomo.
- **Toda cámara que pise un planeta tiene que alcanzar la cara LEJANA de la concha de
  atmósfera**: el cielo desde el suelo es esa cara. A 7 km quedaba a ~3500 y el alcance de
  serie de Godot (4000) bastaba; a 21 km está a más de 20 km y el cielo salía negro hasta un
  arco. Lo tenían tres cámaras: `PilotoAPie`, `PilotFPSController` (sin `far`, o sea 4000) y
  la espejo de `HangarInterior`, que copia la anterior. Los bancos usaban 150000 y no lo
  veían: `CAM_FAR=4000` en `comarcas_shots.gd` lo reproduce.
- **Noche viva** (`NOCHE=1` en `comarcas_shots.gd`, `SIN_NOCHE_VIVA=1` para el antes): la
  estrella está fija, así que la noche es un SITIO. Brillo de flora con la máscara en el alfa
  del color de vértice (`vegetacion_viento.gdshader`, `brillo_noche`); luciérnagas por
  EMISIÓN, no albedo, o no llegan al umbral del resplandor; aurora en `atmosphere.gdshader`.
  Dos tropiezos: una aurora muestreada con 8 capas sale en franjas paralelas (24 capas y
  desfase por píxel), y unas partículas SIN SOMBREAR brillan igual de noche que a mediodía:
  el polen parecía luciérnagas. Se apagan con la noche salvo lo que es luz propia.
- **El suelo reacciona** (`ReaccionesSuelo.gd`, `REACCIONES=1` en `comarcas_shots.gd`) y
  **suena** (`SonidoAmbiente.gd`, carga `.ogg` de `assets/sonidos/biomas/` en caliente con
  `AudioStreamOggVorbis.load_from_file`). Tres tropiezos:
  - **`billboard_keep_scale`**: un material `BILLBOARD_PARTICLES` DESCARTA la escala de cada
    partícula si no se activa. El polvo pedía 6-14 m y salía de 1 m; con escala 1 cubría
    lo mismo (`tests/polvo_aislado.gd` lo mide en treinta segundos).
  - **Polvo del color del suelo, pegado al suelo, no se ve**: tiene que subir y aclararse.
  - **Un banco que emite un efecto efímero antes de que acabe la siembra lo fotografía ya
    muerto**: las ondas (1,4 s) se lanzaban en el fotograma 0 y la foto salía a los 2 s.
    Se cuenta desde que el parche está listo.
  - `ShipAudio` ya pone viento y mar en vuelo: el viento de superficie solo suena a pie.
- **Vuelo rasante sobre el agua** (`EstelaAgua.gd`, `RASANTE=1 REACCIONES=1`): cola de rocio y
  velo en partículas del MUNDO (el chorro de `SalpicaduraAgua` iba pegado a la cámara y no
  dejaba nada atrás; ahora solo moja el cristal), rebufo en un quad y estela en una cinta
  cuyo ancho crece con la edad (la V de Kelvin sale sola). La cinta va 2,4 m sobre el nivel
  medio: el oleaje la tapaba a trozos. Un patrón en coordenadas POLARES sale en rayos y se
  lee como una explosión: el rebufo usa ruido cartesiano desplazado hacia fuera. Los rayos
  alrededor de la sombra que quedan son reflejos del sol en el agua (salen igual apagando
  cada capa nueva con `SIN_REBUFO` / `SIN_POLVO` / `SIN_COLA`).
- **Clima por comarca** (`AmbientePlaneta`, `CLIMA=1`): episodios derivados del reloj (ventanas
  de 10 min), sin red. **El terreno no recibe la niebla del motor** (`fog_disabled`): un
  episodio que solo espesa el FogVolume tiñe los árboles y deja el suelo limpio; hay que
  acortar su calima (`set_bruma`). Y acortar solo `haze_distance` no basta en un planeta
  grande: el shader la mezcla con `haze_distance_high` según la altura medida desde el radio
  NOMINAL, que ya suma cientos de metros de mar y colinas. Escalar las dos, y engordar
  `haze_scale_height` para la tormenta (la capa de 180 m no llegaba a las mesetas).
- **Una niebla densa sin emisión OSCURECE** lo que envuelve: el polvo y la bruma brillan.
- **`emit_particle` sobre un emisor apagado no dibuja nada** (303 rociones lanzados, cero en
  pantalla): grupo de emisores de un disparo que se recolocan y `restart()`.
- **Estela y polvo de naves ajenas** (`ShipController._actualiza_efectos_remotos`): solo a
  menos de 2,5 km de la cámara. Su polvo no toca la hierba (`solo_polvo`): los pisadores del
  pasto son un solo juego de uniformes y el último que escribe gana.
- **Avisos de vuelo de la IA** (`AvisosVuelo.gd`, `tests/avisos_vuelo.gd`): frases GRABADAS en el
  cliente (`tools/graba_avisos_ia.js` con F5), porque F5 tarda segundos por frase. Tres trampas
  del banco: `set_process(false)` en `_initialize` no vale (al entrar en el árbol Godot lo
  vuelve a encender y el nodo corría dos veces por fotograma, con la velocidad medida a 109 en
  vez de 150); volar «recto» por la tangente sube la altura sola (34 m en 1200 m a 21 km) y el
  rasante dejaba de serlo; y en un planeta con casi 1 km de relieve casi cualquier rumbo tiene
  una loma delante, donde avisar es lo correcto: el banco busca un rumbo despejado.
- **Leer una textura de vuelta de la GPU** (`Texture3D.get_data`) en un banco sin ventana
  devuelve vacío: la densidad de nube daba 0 %. `CloudNoise` guarda las imágenes en la CPU.
- **Una sombra de apoyo lejana se pierde en la calima** del terreno, que va por emisión: a 430 m
  ni pintada en rojo puro se veía fuerte. Es lo físico; no merece la pena forzarla.
- Un diccionario de pesos que se suaviza recorriendo sus claves **no alcanza nunca una clave
  nueva** que no esté en el inicial (`AmbientePlaneta._pesos`).

## NPC que trabajan alrededor de un planeta

Los mineros y cargueros de los eventos del mundo (`server/npc_flota.js`) volaron por
primera vez contra el juego de verdad y salieron **tres fallos que ningún banco con un
mundo de mentira podía ver**, todos de la misma familia:

- **El bucle de simulación da por hecho que toda nave es un jugador.** Tres ramas
  distintas intentaron pilotar a un minero que ya tenía piloto: la de aterrizaje lo
  daba por posado sobre un casquete polar y por despegado al tick siguiente, en bucle;
  la de inercia le sumaba un avance propio; y `ship.manualFlight = !autoMode` lo metía
  entero en el modelo de vuelo atmosférico del jugador. El síntoma de esta última:
  un minero de crucero 60 **decía ir a 21** (que es `maxSpeed * 0.35`, el freno de
  aproximación) **y se movía a 35**. Cualquier rama que escriba posición, rumbo o
  `speed` necesita una guarda para las naves con piloto propio, y conviene que sea
  **una sola bandera** (`ship.oficio`) leída al principio del cuerpo del bucle.
- **En órbita, la línea recta entre dos puntos atraviesa el planeta.** Un solo punto de
  paso sobre el destino **no basta**: si el cinturón y la ciudad están en caras
  opuestas, la cuerda entre dos puntos altos antipodales pasa por el centro. Hay que
  **rodear**: recalcular en cada tick un objetivo a la altura de paso unos veinte grados
  más cerca del destino. Medido: con la versión de un solo punto, la nave pasaba a
  **138 unidades del centro de un planeta de 7000**.
- **Un banco que solo pasa la primera vez no es un banco.** `persistencia.js` borraba su
  ficha del disco al arrancar, pero el servidor vivo tiene al piloto en **memoria** y lo
  vuelve a guardar encima: la segunda ejecución seguida fallaba en su primera línea sin
  que hubiera nada roto. Token nuevo en cada ejecución.

Y una regla de diseño que conviene no perder: **nada aparece ni desaparece a menos de
cuatro kilómetros de un piloto.** Un NPC que termina su faena no se borra donde se le ve:
pone rumbo afuera y solo deja de existir lejos y sin testigos; una roca agotada se queda
de piedra vacía hasta que nadie la mira. Es la misma función (`Flota.alguienMira`) para
las dos cosas, porque tener dos sería tener una mal.

## Efectos que son función del tiempo Y de un libro de cuentas

La regla de `server/eventos.js` —*el efecto es una función del tiempo, no una mutación*—
sobrevive intacta al añadirle que el mundo consuma el evento, y merece la pena entender
por qué. Lo que se guarda no es un precio ni un estado: es un **apunte de lo que se
llevaron** (`vetas`, una cifra por roca, y `movido`). La fuerza del evento es
`reloj × lo que queda`, así que:

- sigue sin haber nada que limpiar: pasado el plazo vale cero por sí sola;
- un reinicio a media hora del evento **no rellena el cinturón**, que es justo lo que
  pasaba derivando las rocas de la semilla sin apunte;
- y el índice de la roca tiene que viajar con ella (`indiceVeta`), o minar una descuenta
  de otra.

## La nave posada se ASIENTA sobre el relieve (AsientoNave.gd)

El servidor posa la nave con el origen 3 u sobre el suelo del punto CENTRAL y recta a la
radial. Con 38 m de Freelancer eso dejaba, en laderas y lomas, patas colgando hasta 11 m y
el relieve atravesando la panza hasta 13 m (`tests/asiento_nave.gd` con `SIN_ASIENTO=1`:
58 de 60 sitios sin una sola pata bien apoyada). Ahora el cliente calcula el asiento con la
misma función de terreno y lo aplica como **desfase visual** del pivote (como el ascensor
del hangar): inclinación, alza y la extensión de cada pata (sus nodos `Tren_Pata_*`, que la
animación solo gira). Resultado: panza siempre libre, 47 de 60 sitios con 4 o 5 patas.

- **Minimizar "cuánto cuelga cada pata" no es cómo se posa una nave.** En una cresta dejaba
  la nave en equilibrio sobre las dos patas del medio, con morro y cola al aire —justo la
  queja del jugador—. Lo que vale es la **pose de menor energía**: centro de masas lo más
  bajo posible más la de los muelles; así se vence hacia el lado en el que se apoyaría.
- **El plano de mínimos cuadrados por el suelo de las patas es solo el punto de partida.**
  Con una joroba bajo la panza la nave sube y ese plano deja las patas lejos: hace falta
  buscar la inclinación (rejilla gruesa y fina, ~80 pruebas).
- **Eso cuesta ~85 ms: va en `WorkerThreadPool`**, con la función de terreno pura (nada del
  árbol ni de la red), y sobre cubiertas de puesto o vivienda no se asienta nada.
- **Lo que se deshace al despegar lo pinta la predicción sin suavizar**: el giro del asiento
  se guarda aparte (`_asiento_q`) y se aplica también en esa rama, o la nave pega un salto
  de hasta 24° al despegar.
- Los sitios que quedan mal (13 de 60, todos elegidos entre laderas de 7° a 26°) son jorobas
  bajo la panza o cimas puntiagudas, donde una nave real tampoco apoyaría las cinco patas.
- Fotos antes/ahora con la nave del juego: `tests/asiento_fotos.gd` (`CASOS=6,5,13`).
- **El interior caminable es OTRA copia de la nave y hay que moverla también.**
  `HangarInterior._monta_interior` colocaba la vista del interior con la vertical del planeta
  guardada al montar la escotilla: por fuera la nave quedaba bien y por dentro la loma
  asomaba por el suelo de la bodega (medido: hasta 5,4 m bajo el terreno). Se toma del
  pivote de la nave en el momento de entrar; ahora el piso queda siempre 0,76 m o más por
  encima. Todo lo que se dibuje "donde está la nave" tiene que leer el pivote, no rehacer
  la cuenta con la radial.

## La base de la actitud tiene que ser una rotación exacta

`ShipController._aplica_actitud` arma la base de la nave a mano —lado, arriba, morro— y
se la pasa a `Quaternion()`. Godot exige que esa base sea una rotación **exacta**:
determinante 1 con tolerancia `UNIT_EPSILON` = 1e-5. Una sola pasada de Gram-Schmidt
(`arriba - morro * arriba.dot(morro)`) no basta en el caso peor:

**Cuando la nave sube o baja en vertical sobre un planeta**, el morro y la vertical del
sitio apuntan casi a lo mismo, así que `arriba` sale de restar dos vectores casi iguales
—la operación peor condicionada que hay— y lo que queda es corto y casi todo error.
Medido en `client/tests/actitud_base.gd`: a **0,1 grados** entre los dos vectores el error
llega a **1.2e-4, doce veces la tolerancia**. El motor no rompe nada (usa la base igual)
pero suelta un error **por fotograma**, y eso tapa los errores que sí importan: **1305
errores en 40 segundos** de juego.

El remedio es una palabra, `objetivo.orthonormalized()`, y la guarda existente
(`if plano.length_squared() < 0.000001`) no lo cubre: entre 1e-6 y 1e-3 el resultado es
malo sin ser degenerado.

Salió con la flota civil de los eventos, que baja en vertical a descargar sobre la
plataforma. Antes no aparecía porque **nada volaba en vertical durante minutos seguidos**:
el jugador pasa por esa orientación un instante y sigue.

## Un NPC que va "hacia" algo acaba DENTRO de ello

Lo dijo el juego, no un banco: el radar marcaba «Minero a 11 m» y no había nada que ver.
Los dos mineros estaban en las **coordenadas exactas** del asteroide —dentro de la piedra,
y dentro el uno del otro.

Dos causas, las dos fáciles de repetir:

- **Se vuela al punto y se comprueba después de moverse.** El bucle era «muévete hacia la
  roca; si ya estás a tiro, pica», así que seguía acercándose hasta el centro. Un NPC
  necesita un **sitio donde pararse**, distinto del sitio al que va: se vuela a un
  apartadero al lado y lo que decide si se puede trabajar sigue siendo la distancia a la
  cosa.
- **Dos naves con el mismo destino acaban en la misma coordenada.** La roca más cercana lo
  es para los dos mineros, y la plataforma de una ciudad es un punto solo al que van
  cuatro naves. Cada una necesita su propio hueco: un círculo alrededor del destino con el
  **ángulo áureo** (137,5°), que reparte bien unos pocos puntos —con múltiplos de 90° el
  quinto vuelve al sitio del primero—. Y para las rocas, además, preferir una que no tenga
  ya minero: si no, el cinturón se vacía de una en una y el resto se queda intacto.

Y el banco que lo tapaba: su mundo de mentira tenía **el reloj parado**. La flota espera
25 s entre dar de alta una nave y la siguiente para que no aparezcan en formación, y con
`ahora` fijo esa espera no vencía nunca: todo se estaba midiendo **con un minero en vez de
dos**, y por eso ninguna prueba veía el amontonamiento. Si el módulo mira el reloj, el
banco tiene que moverlo.

## «Sigue vivo» y «se puede ir» no son lo mismo

Un evento del mundo vive hasta que termina de recuperar el precio, que puede ser un día
entero después de que su cinturón se agote. La lista en pantalla lleva **distancia y
flecha**, o sea que es un indicador de rumbo, y estaba mostrando lo que seguía *vivo*:
apuntaba a «Agua Pesada (veta agotada) · 76 m · ←», mandando al piloto a volar setenta y
seis metros para encontrarse el vacío.

Son dos preguntas distintas y hacen falta las dos:

- **vivo** (`ahora < finRecuperacion`) → el precio todavía se está moviendo.
- **navegable** (`enEfecto(ev) && restante(ev) > 0`) → queda algo allí que hacer.

El titular se da igualmente cuando entras: enterarse de lo que pasó vale aunque ya no se
pueda aprovechar. Lo que no vale es una flecha.

Dos trampas al arreglarlo:

- **La lista que se reemplaza tiene que mandarse aunque esté vacía.** El servidor la
  enviaba sólo si había algo, así que el último evento se quedaba en pantalla para
  siempre: justo el caso que importa era el único que no se contaba.
- **Filtrar por el porcentaje y no por las unidades.** `resto` va redondeado a tres
  decimales; una veta de 18.000 con una unidad dentro da `0.000` y desaparecería del radar
  teniendo todavía mineral. Se decide con `restante`, que son enteros.

## Facciones: quién dispara a quién

La IA de combate de este repositorio vivió años con una sola regla —«los NPC atacan a lo
que no sea NPC»— y por eso dos NPC **nunca se habían disparado**: una facción era un emoji
en el nombre (`🏴‍☠️ Drone Pirata Alfa`) y nadie leía eso. Al convertirla en un dato
(`server/facciones.js`, campo `faccion` en la nave) salen tres cosas que conviene no
olvidar:

- **La hostilidad NO es simétrica.** `esHostil(a, b)` significa «a le dispara a b», no «son
  enemigos». Un pirata ataca a un minero civil; el minero no ataca a nadie porque va
  desarmado. Con una relación simétrica eso no se puede escribir.
- **Dos guardas que antes venían gratis hay que escribirlas.** El filtro `other.isNPC`
  dejaba fuera por accidente a los asteroides y los planetas, que también son NPC. Al
  cambiarlo por facciones hay que excluir explícitamente lo que no sea `entityType ===
  'ship'` —y a uno mismo, que también está en el mapa— o los piratas abren fuego contra un
  planeta.
- **El defecto tiene que preservar el mundo que ya existe.** Un NPC sin facción es pirata,
  que es lo único que había antes; así los sistemas ya escritos se siguen portando igual
  sin tocar una línea de sus datos.

Y una consecuencia buscada: desde que el combate va por bandos, un pirata sí le dispara a
un minero civil. Eso obliga a que la flota civil sepa esquivar (`Eventos.peligros` +
`npc_flota.enPeligro`), y de ahí sale la economía de una batalla **sin tocar un solo
precio**: los cargueros que cerraban una escasez no llegan, así que la escasez se alarga y
la ciudad sigue pagando de más. El precio sube porque nadie pudo llevar la carga.

Detalles que costaron una vuelta:

- **Una batalla no acaba cuando no queda nadie, acaba cuando no queda nadie DE UN LADO.**
  Mirar `restante` —la suma de los dos bandos— no vale: cuando uno cae entero, al otro le
  sobra casco y la suma sigue siendo grande.
- **Con recarga pasiva de escudo un combate no termina nunca.** Tres puntos por segundo son
  más de lo que hace un cañón de línea. La regla («las naves de una batalla no recargan»)
  vive en `batalla.js` y no dentro del bucle del servidor, precisamente para que el banco
  pueda aplicar la misma y ver el fallo: medido rompiéndolo, la batalla llegaba al tope de
  una hora simulada sin decidirse.
- **`initNpcData` sólo corre si la nave no tiene `aiState`,** y decide el alcance de radar
  buscando la palabra «Crucero» en el nombre. Para una flota de batalla hay que poner las
  distancias a mano: dos bandos plantados más lejos que su alcance de detección se quedan
  mirándose.

### El precio de tener un valor por defecto

`Facciones.de()` devuelve `pirata` para un NPC sin facción, y eso es correcto —es lo que
mantiene funcionando el mundo ya escrito sin tocar sus datos—. Pero un defecto silencioso
se cobra lo suyo: **la flota civil no llevaba facción**, así que el juego la tomaba por
pirata, y se rompieron tres cosas a la vez sin un solo error en consola:

- los piratas dejaban en paz a los mineros, por creerlos de los suyos;
- la guardia les disparaba;
- y la propia flota se marcaba **a sí misma** como zona de combate y se bloqueaba el
  trabajo.

Se vio contando naves por bando contra el servidor de verdad: *cinco piratas y cero
civiles*, y cuatro de esos cinco eran cargueros. Ningún banco lo veía porque ninguno
preguntaba por la facción de un minero. Cuando una función tiene un valor por defecto,
hay que probar que cada productor pone el suyo, no sólo que la función lo devuelve.

### Dos correcciones de comportamiento que el combate por bandos obliga a hacer

- **Correa.** Con un solo objetivo posible —el jugador— no hacía falta: si huía, el NPC
  salía del radio de detección y volvía solo. Persiguiendo a un carguero civil, que cruza
  el sistema entero, el pirata se iba detrás y acababa disparando a un piloto recién
  llegado **en el punto de entrada**. Un radio máximo desde su casa, comprobado *antes* de
  buscar objetivo para que el de vuelta no encuentre otro por el camino.
- **Prioridad de objetivo.** Con un civil cerca y un jugador lejos, «el más cercano» hace
  que el pirata te ignore para tirotear al carguero que te pasa al lado. El jugador va
  primero; es una decisión de juego, y de paso el civil deja de ser el blanco fácil que
  siempre está más cerca.

### Guardar lo que pasa DENTRO de un evento

El ejecutor sólo escribía el archivo cuando **aparecía o moría** un evento. Todo lo que
ocurre dentro —la veta que se vacía, las naves que caen, la carga que llega— no llegaba al
disco hasta que por casualidad se sorteara otro, así que un reinicio en medio devolvía el
cinturón a como estaba la última vez que hubo suerte. El banco de módulo pasaba, porque
probaba la ida y vuelta por `valida()` y ésa estaba bien: el paso que faltaba era el de
antes. Se arregla con una firma barata de los libros (`Eventos.firma`) y guardando cuando
cambia; y se prueba de la única forma que vale, `server/tests/reinicio_evento.js`: minar,
**matar el servidor**, levantarlo y mirar.

## Progresión: dónde se gastan los créditos

Todo lo que produce dinero —la veta que se agota, la escasez que paga de más, los restos
de una batalla— desemboca en un número que sube en una esquina de la pantalla. Si no hay
en qué gastarlo, llegar el primero a la veta no significa nada. Cuando se montó esto, el
único sumidero eran las tres ampliaciones de bodega —**15.000 en total**— y el piloto ya
tenía 18.215: se lo había comido entero.

### Guardar el NIVEL, no el número

Es la misma regla que sostiene los eventos del mundo —derivar, no guardar— y aquí evita
una clase entera de fallos:

- En el disco sólo va `modulos: {bodega: 2}`. Los 700 m³ se recalculan al entrar.
- `aplica()` calcula **desde la base**, nunca sumando sobre lo que hubiera. Sumar es cómo
  una bodega de 500 acaba valiendo 1.100 tras tres reconexiones; medido rompiéndolo.
- Reequilibrar la tabla arregla también las naves ya compradas, en vez de que arrastren
  para siempre un número calculado con la tabla vieja.
- Un campo jubilado (`cargoUpgrades`) se convierte al cargar, y se queda con **el mayor**
  de los dos valores: el campo viejo sólo puede significar niveles ya pagados.
- La migración va en un único punto de entrada (`aplicaFicha`). Si se hiciera en cada
  sitio que lee la capacidad, tarde o temprano habría uno que no lo hace.

### Errores que se pagaron montándolo

- **Una constante no se puede mejorar.** El ritmo de minado lo decidía `MINERIA_PULSO_S`
  dentro del bucle. El módulo escribía el campo de la nave y no pasaba nada. Lo único que
  distingue «el campo vale 2,5» de «la veta se pela antes» es medirlo con el juego
  corriendo: 4u frente a 7u en veinte segundos.
- **El cliente suponía que el máximo era 100.** El estado del jugador no mandaba
  `maxArmor`/`maxShield` porque nunca cambiaban. Con blindaje de 250, el panel restaba
  100 − 150, se quedaba en cero y una nave a media vida salía como «sin daños».
- **Dos sitios con el precio escrito es un sitio de más.** La ampliación de bodega vivía
  en `economy.js` con sus propias constantes; al volverse un módulo, ese cálculo pasa a
  ser un recado a `modulos.js`. El banco comprueba que el camino viejo y el nuevo cobran
  lo mismo.
- **Lo que se enseña tiene que ser lo que se cobra.** El catálogo y la compra calculan por
  el mismo sitio; en cuanto una ciudad tiene recargo, calcular por separado los separa. Es
  el mismo fallo que ya se pagó con la tabla de precios del mineral.
- **No repartas una decisión de diseño ya tomada.** Al dar bodega también a la refinería,
  el banco de economía saltó con «solo el astillero amplía bodegas». Tenía razón: repartir
  lo que vende cada ciudad entre dos devuelve el mapa a un menú de destinos
  intercambiables. La excepción con carácter es el puerto, que vende de todo **con
  recargo**, que es lo que ya hacía con el mineral.
- **El banco de ritmo (`progresion.js`) es el que ve el agujero.** Ninguna función estaba
  mal cuando el sumidero se compraba en un viaje, y ninguna lo está ahora: lo que se mide
  ahí son horas de juego, no valores de retorno.

### El detector del suite de roturas también se rompe

Validar un arreglo rompiéndolo a propósito sólo vale si el suite sabe leer el resultado.
El mío decidía «cazada» buscando la palabra `FALLOS` en la salida, y `economia.js` escribe
`COMPROBACIONES FALLIDAS`: una rotura real salía como escapada. **Se decide por el código
de salida**, que es lo único que todos los bancos respetan igual.

### Fotos de interfaz con `--script`

Dos trampas, las dos silenciosas:

- `preload` de un script que nombra un autoload **falla al compilar**, porque el script de
  `--script` se compila antes de que se instalen los autoload. Se carga con `load()` en
  ejecución.
- Un `await` dentro de `_process` de un `SceneTree` hace que deje de devolver un bool: el
  bucle principal lo toma por «ya está» y el programa se va sin escribir una imagen ni un
  error. Se hace por cuadros, con una máquina de estados.


## App de administración y buzón de eventos

La app (`admin/`) convierte una idea en un plan de eventos con Claude y lo deja en el buzón del
servidor. Decisiones que no hay que deshacer por accidente:

### Un solo escritor del archivo del mundo

`eventos.json` lo reescribe el servidor cada vez que se mueve un libro de cuentas. Cualquier otro
proceso que escriba en él pierde contra el siguiente guardado —se pagó sembrando una batalla a mano
con el juego en marcha—. Por eso la app **deja cartas** en `data/buzon/` y el servidor contesta
cada una moviéndola a `aceptados/` o `rechazados/` con el motivo. Si el juego está apagado, esperan.

### Programado quiere decir inerte, y el titular sale al empezar

Todo el mundo ya comparaba la hora (`enEfecto`, `fuerza`, flota, rocas), así que un evento futuro
no hacía nada antes de tiempo. Lo que sí estaba mal: la noticia se mandaba **al crearse**. Ahora
sale en `sincronizaEventos` en cuanto empieza, queda apuntada en `ev.anunciado` —y en la firma, o no
se guarda y un reinicio la repite—, y `s_init` sólo cuenta lo que ya empezó. Un archivo de antes del
campo da por anunciado lo que ya había empezado, o el primer arranque repetiría todos los titulares.

Lo programado **no** cuenta para `MAX_VIVOS`: una cola de la semana que viene dejaría el mundo sin
sorteos hasta entonces.

### Las reglas de admisión, en un solo sitio

`Buzon.admite` la usan el servidor al leer la carta **y** la vista previa de la app, con el mismo
catálogo (`data/mundo.json`, que escribe el servidor al arrancar). La colocación de un hallazgo tira
dados: con un azar con semilla, la vista previa y el mundo lo ponen en el mismo sitio. Lo que se
recorta no se calla: `ajustes` lo cuenta ("impacto 0,9 → 0,6").

`Eventos.valida` no mira facciones a propósito (es el ejecutor); la admisión sí: una batalla entre
dos bandos que no se disparan no termina nunca, bloquea la ruta hasta que vence el reloj y no deja
restos.

### El helper de zod del SDK borra los `enum`

`zodOutputFormat` pasa el esquema por un transformador que no reconoce `enum` y lo convierte en
texto dentro de la descripción. La API recibía `ciudadId: string` con la lista como sugerencia, y la
IA **sí** podía inventarse una ciudad. Se vio mirando el esquema que de verdad viajaba, no el que se
escribió. Se manda `z.toJSONSchema(...)` (ya sale estricto; hay que quitar `$schema`) y se valida la
respuesta con el mismo zod. El banco comprueba `props.ciudadId.enum`, no que el id "aparezca" en el
texto: con el helper también aparecía.

Se usa `create` y no `parse`: con `parse`, una respuesta rechazada o cortada revienta al leerse como
JSON antes de poder mirar `stop_reason`.

### Bancos de extremo a extremo con el juego en marcha

Los bancos que apartan y reponen archivos de `server/data` sólo funcionan si no hay otro servidor
usando la carpeta: con el buzón, dos servidores se quitan las cartas. `NAVES_DATA` (en `rutas.js`)
da a cada servidor su carpeta; los bancos nuevos la usan con un directorio temporal. Los antiguos
siguen apartando archivos: **para el juego antes de correrlos**.

### Errores del método que se pagaron aquí

- **Un banco que copia la regla no prueba la regla.** La comprobación de "un reinicio no repite
  titulares" reimplementaba lo que hace `Eventos.carga` en vez de llamarla con un archivo; habría
  pasado aunque `carga` lo hubiera perdido. Se cambió a escribir el archivo y cargarlo.
- **Una rotura mal escrita parece un banco ciego.** `if (false && !A || !B)` sigue evaluando `B`:
  la regla seguía viva y el suite la dio por escapada. Antes de concluir que un banco no ve algo,
  comprueba que la rotura rompe.
- **No metas JS con comillas invertidas en un `node -e "..."` de bash.** Bash las ejecuta como
  órdenes: un bloque de Markdown con `` `node app.js` `` lanzó la app. Los parches con plantillas de
  texto van en un archivo.

## Motor de IA intercambiable (Claude / llama.cpp local)

Se probó contra un `llama-server` real (Qwen3, 9B, razonador) antes de escribir el backend, no
después. Dos hallazgos que no se ven con un cliente falso:

- **Un modelo con razonamiento puede gastar todo el margen "pensando" y no llegar a escribir el
  plan.** Con 300 tokens de margen no escribía ni una letra de la respuesta —todo era
  `reasoning_content`—. Se apaga con `chat_template_kwargs: {enable_thinking: false}` (propio de
  las plantillas de Qwen3; en un modelo que no lo reconozca, se ignora sin más). Por eso viene
  **apagado por defecto**, y el error de "se quedó pensando" se distingue del de "cortado por
  largo" mirando si hay `reasoning_content` sin `content`.
- **Un modelo pequeño se salta reglas de dominio que uno grande no se saltaría.** Con el esquema
  real (enums de ciudades y facciones incluidos), produjo JSON perfectamente válido pero eligió
  una batalla entre dos facciones que no se disparan en los dos sentidos. Esto no se arregla en
  el backend —no tiene por qué saber de facciones—: lo cachea `Buzon.admite`, la MISMA función
  que usa el servidor del juego. La arquitectura ya estaba pensada para esto: la vista previa y
  el servidor comparten reglas, así que un motor más débil solo produce más rechazos con motivo
  en pantalla, nunca un evento inválido en el mundo.

Estructura: `admin/prompt.js` (esquema e instrucciones, sin depender de ningún SDK),
`admin/backends/{anthropic,llamacpp}.js` (mismo contrato: `generaPlan` nunca lanza, devuelve
`{ok:false, tipo, razon}` con un motivo enseñable), `admin/ia.js` como despachador que lee
`NAVES_IA_BACKEND` **en cada llamada** —no al cargar el módulo, o un banco que cambia la
variable a mitad de prueba se queda con el motor viejo—.

No se usa el helper `zodOutputFormat` del SDK de Anthropic para llama.cpp: solo hay que generar
un JSON Schema con `enum`, y ese helper ya se sabía que los convertía en texto (ver la nota de
`admin/ia.js` sobre por qué el esquema se manda a mano). `z.toJSONSchema` sirve para los dos
motores por igual.

Bancos: `admin/tests/ia_llamacpp.js` (con un `fetch` inyectado, sin red) reproduce exactamente
las respuestas que dio el servidor real durante las pruebas manuales -incluida la de "se quedó
pensando"-. `admin/tests/ia_llamacpp_en_vivo.js` es el único banco del proyecto que depende de
infraestructura ya arrancada fuera de su control: si no hay servidor escuchando, se salta con
`exit 0` en vez de fallar -no todas las máquinas van a tener un modelo cargado-.

## El oficio de transportista: puestos, cajas, bodegas y contratos

Todo el bucle —tablón, cajas físicas, bodega caminable, vuelo, entrega y recibo— tiene banco
de punta a punta con Main.tscn (`server/tests/contrato_cliente_real.js`,
`carga_cliente_real.js` con `NAVE=`/`SCRIPT=`), y bancos de servidor por pieza
(`puestos.js`, `cajas_en_juego.js`, `carga_fisica.js`, `contratos.js`,
`carga_especial_en_juego.js`, `riesgos_en_juego.js`, `empresas.js`).

### Una sola fuente, generada, para lo que se ve y lo que se valida

- **Puestos:** `blender/puestos_carga.py` adapta los cinco GLB de superficie y escribe a la vez
  `client/assets/puestos/*.glb` y `server/puestos_modelos.json` (ranuras, bahías, terminal, pista,
  cajas de colisión). El servidor valida con ese JSON y se lo manda al cliente en `s_init`.
- **Bodegas:** `server/bodegas.json` (salas, zonas de carga, anclajes, portón) lo leen
  `deco_nave.js`, `bodegas.js`, el cliente y los scripts de Blender de los interiores.
- **Cajas:** `server/cajas_tallas.json` da las medidas al servidor y a `tools/blender_cajas_carga.py`.

### Errores pagados

- **La cubierta de un puesto es un PLANO**, no una cáscara a radio fijo: el suelo en la dirección
  `d` está a `deckRadius / (d·n)`. Con radio fijo, un modelo plano de 78 m flota 0,4 m en el borde.
  La cuenta está en `Puestos.sueloEn`, `NetworkManager.suelo_de_puesto` y la usan
  `getGroundRadius`, `PilotFPSController._suelo_bajo` y `PrediccionVuelo._suelo`.
- **No redondear el marco de un puesto.** Con `n` a seis decimales deja de ser unitario (1e-6) y a
  7 km del centro eso son milímetros de error en el plano. Van en doble precisión entera.
- **Cuatro veces el mismo fallo de cara trasera:** triángulos hechos a mano con el giro al revés y
  `cull_disabled` → Godot invierte la normal en el sombreado y la losa sale iluminada por debajo
  (azul oscura a pleno sol). Giro horario visto desde fuera.
- **Colores de vértice en sRGB** (`vertex_color_is_srgb`): un albedo lineal de 0,34 con la luz del
  juego sale blanco.
- **Más candidatas para sitios pequeños.** Con las 700 de las ciudades (una cada ~940 m) el mejor
  sitio de Jita Prime tenía 7,6 m de desnivel; con 4000, criba gruesa y 80 finalistas, 3-9 m.
- **Precargar un script que usa el autoload `NetworkManager` desde un `--script`** lo compila antes
  de que exista el autoload, falla, y ese script queda roto en caché también para Main.tscn (los
  puestos salían como `Node3D` pelado). En los bancos, llamar por la instancia, no con `preload`.
- **Tras plantar al piloto con `setup_orientation`, esperar ~0,3 s antes de pedir nada al
  servidor:** la pose a pie sale cada 0,1 s y el servidor mide distancias contra la última.
- **La nave se "posa" desde 14 m** (`TOUCHDOWN_ALTITUDE`): la velocidad de bajada en ese instante no
  es la del contacto. El golpe a la carga descuenta una frenada de 15 m/s² sobre la altura que quedaba.
- **Contacto en reposo no es golpe.** Una caja apretada contra el mamparo mientras la nave empuja
  recibía un "choque" por subpaso (60 por segundo) y acababa al 0 %. Solo cuenta si ha recorrido algo.
- **El objetivo apuntado aguanta 0,25 s** (un fotograma sin acierto cortaba la R mantenida), pero
  solo si el piloto no se ha movido: al cruzar una puerta, la E tiene que ser para la puerta.
- **Con reloj acelerado en un banco, separar lo que se acelera:** la temperatura puede ir a x300;
  una fuga a x300 destruye la nave en un tic.
- **El tablón tiene que reaccionar:** las ofertas viejas no caducan en media hora; cuando un destino
  entra en demanda urgente, el productor cambia su oferta más antigua por una urgente.
