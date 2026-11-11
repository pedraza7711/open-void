# Guía: pueblos procedurales por bioma (hecho en el desierto, ahora para la nieve)

Escrita el 13/10/2026 al terminar los pueblos del desierto. Sirve para repetir lo mismo en otro
bioma (nieve) **sin volver a tropezar** con los problemas que aparecieron. Léela entera antes de
empezar; también la memoria `pueblos-desierto.md` y [[casa-terreno-allanado]].

---

## 1. Qué se hizo en el desierto (resumen)

En planetas áridos/cañón, los 5 **puestos de carga** (donde se toman los contratos de envío) dejaron
de ser un modelo fijo sobre una losa y pasaron a ser **pueblos generados por semilla**:

| Capa | Archivo | Qué hace |
|---|---|---|
| Kit Blender | `tools/blender_pueblo_kit.py` | Construye ~85 piezas (`pb_*`) y exporta `client/assets/pueblo/pb_*.glb` + `kit.json` (copia en `server/pueblo_kit.json`: colisiones, huellas, alturas, anclas). |
| Generador | `server/pueblos.js` | Puro y determinista: semilla + tipo + `suelo(x,z)` → plano (piezas, ranuras, bahías, terminal, pista, cables, luces, vida, tierra pisada). |
| Integración servidor | `server/puestos.js` | `esArido`, `hazPueblo`, `planoDe` (lazy, en caché), `allanadosDe`, `modelo(puesto)`. |
| Suelo servidor | `server/server.js` `getGroundRadius` | Los pueblos allanan su plaza (antes que las casas). `eShip.allanados`. |
| Cliente | `client/scripts/PuebloDesierto.gd` | Monta el plano: MultiMesh, shader de polvo, zócalos, tierra pisada, cables y guirnaldas, balizas, luces de noche y vida. |
| Cliente | `PuestosCarga.gd` `_construye_pueblo`, `_suelo_local` | Si el puesto trae `plano`, monta el pueblo en vez de la losa. |
| Cliente | `NetworkManager.gd` | `get_allanados_for_planet`, `modelo_de_puesto`, `en_puesto`; `suelo_de_puesto` devuelve -1 en pueblos. |
| Vista sin juego | `server/tests/pueblo_plano_prueba.js` + `tools/blender_pueblo_vista.py` | Genera un plano sobre dunas falsas y lo renderiza en Blender. |
| Banco real | `client/tests/pueblo_real.gd` + opción `PUEBLO=` de `carga_cliente_real.js` | Fotos y fps en el juego de verdad. |

---

## 2. Antes de escribir código: preguntar al usuario

Con `AskUserQuestion` (en el desierto fueron estas, y las respuestas importaron):

1. **Qué planetas.** En el desierto: solo áridos y cañones (el resto conserva su modelo).
2. **Los 5 tipos** (colonia, puerto_industrial, investigacion, deposito, avanzado): ¿se mantienen,
   cada uno con su «sabor»? En el desierto: sí.
3. **Vida:** puesteros, paseantes y trineos. El usuario **NO quiere animales** (lo dijo a mitad).
   Volver a preguntarlo para la nieve.
4. **Interiores:** el usuario quiere cantina y tienda **visitables** y con un **kit de interiores
   procedural** que cambie en cada pueblo (lo lleva otra sesión: «Interiores de cantina y tienda»).
   Coordinarse con ella para no duplicar.
5. **Terreno:** plaza y pista allanadas, y el resto sobre el relieve con zócalo. Así se hizo y gustó.

Reglas del usuario que valen siempre:
- **Responder en español.**
- **Mandar capturas con `SendUserFile`**: sigue el trabajo desde el móvil.
- **Nada de nombres de franquicias.**
- **«Esmérate en los modelos»**: quiere mucho detalle.

---

## 3. Pasos, en orden

### 3.1 Criterio del bioma
- La nieve es la familia **`helado`** de `server/receta_planeta.js` (`p.perfil.familia === 'helado'`).
  Solo la tienen los **planetas generados**; los de los sistemas a mano (Jita, Kaisu…) no tienen
  `perfil`. Para el banco hay que localizar un planeta helado generado (ver la opción `GENERADO` de
  `carga_cliente_real.js` y `Galaxia`).
- **No dupliques el sistema.** Generaliza: en `puestos.js`, en vez de `esArido` → `pueblo: true`,
  usar una función `estiloDe(planeta)` que devuelva `'desierto' | 'nieve' | null`, y guardar
  `p.estilo` en el puesto. El cliente y el generador eligen el kit por `estilo`.

### 3.2 Kit de Blender (`tools/blender_pueblo_nieve_kit.py`, prefijo `pn_`)
- Parte de `blender_pueblo_kit.py`: reutiliza `G`, `objeto_blando`, `_une_materiales`, `exporta`,
  `masa()` y los detalles de fachada. Cambia las paletas, las formas y el atrezzo según las láminas
  nuevas.
- Blender debe estar abierto (MCP en el puerto 9876). En el MCP **no hay `bpy.context.object`**:
  la geometría se hace con `bpy.data.meshes.new` + `from_pydata` (ya lo hace `Pieza`).
- Ejecutar por el MCP: `ns = {"SOLO_CONSTRUIR": True}; exec(open(ruta).read(), ns); ns["genera_todo"]()`.
- **Ejes:** el kit escribe en ejes de Godot (y arriba). Frente de cada pieza = **-Z**. Origen = centro
  de la huella a ras de suelo. Solo se gira en **cuartos de vuelta** (las cajas de colisión siguen
  alineadas).
- Después de exportar: `"E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --import`.
  Sin eso, los GLB nuevos no cargan.

### 3.3 Generador (`server/pueblos.js`)
- Parametrizar por estilo: tabla `ESTILOS = { desierto: {kit, casas, sabor por tipo, prefijo}, nieve: {...} }`.
  La lógica (frentes de calle, mercado, cables, azoteas, asentar, vida) es común.
- Mantener **el mismo nº de ranuras y bahías** que `puestos_modelos.json` del tipo (`nRanuras`, `nBahias`).
- Devolver lo mismo que hoy: `ranuras [{n,pos}]`, `bahias [{n,centro,ancho,fondo}]` (ancho = medida
  en X ya girada), `terminal {pos,mira}`, `pista {centro,radio}`, `balizas`, `lucesBahia`, `luces`,
  `cables`, `vida`, `suelos`, `radio`.

### 3.4 Servidor
- `Puestos.modelo(puesto)` **recibe el puesto, no el tipo**. Ya está cambiado en: `comercio.js`,
  `contratos.js` (×2), `juego/cajas.js` (×4), `juego/conexiones.js`, `juego/contratos.js` (×2) y
  `misiones_grupo.js`. Si aparece una llamada nueva con `.tipo`, cámbiala.
- `getGroundRadius`: un puesto-pueblo **no** usa `sueloEn` (no tiene cubierta); allana con
  `Viviendas.sueloCasas(planetEnt.allanados, …)`.
- `juego/bucle.js`: al posarse, la pendiente solo se ignora dentro de la plaza (`platformRadius`).

### 3.5 Cliente
- Generalizar `PuebloDesierto.gd` → que tome `RUTA`, `KIT` y la tabla de materiales según
  `plano.estilo` (o crear `PuebloNieve.gd` heredando).
- El suelo allanado se calcula en **5 sitios del cliente**, todos con `get_allanados_for_planet`:
  `CameraOrbit.gd`, `ColocarCasa.gd`, `PilotFPSController.gd`, `PrediccionVuelo.gd` y
  `PlanetHousing.gd` → `PlanetSurface.set_casas` (malla del terreno y vedas de vegetación). La
  `veda` del pueblo cubre el pueblo entero, no solo la plaza.

### 3.6 Probar
1. `node server/tests/pueblo_plano_prueba.js <json> <semilla> <tipo>` y luego, por el MCP,
   `PLANO=…; VISTAS=[…]; exec(open("tools/blender_pueblo_vista.py").read())` → render en Blender.
2. `node server/tests/puestos.js` (incluye `compruebaPueblo`: ranuras y bahías a ras de suelo, nada
   sobre la pista, ninguna pieza flota y el plano pesa menos de 40 KB).
3. `node server/tests/contratos.js`, `node server/tests/cajas_en_juego.js` y
   `PUEBLO=1 node server/tests/cajas_en_juego.js` (adaptar a un planeta helado).
4. Banco real: `PUEBLO=dia SCRIPT=pueblo_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`
   (adaptar la opción `PUEBLO` al planeta helado). Medir con `SIN_PUEBLOS=1`, `PUEBLO_SIN_VIDA=1` y
   `PUEBLO_SIN_SOMBRA=1`.

---

## 4. Problemas que aparecieron (y cómo se resolvieron)

**Terminales de viajeros (03/11/2026)**
- **Losas a ras del allanado tapadas por el terreno:** el parche del relieve sube entre vértices. Hundir el
  allanado (`HUNDE` 0,08 en terminales.js) y poner la cara de la losa a y = 0.
- **Cara de arriba salmón:** detalles finos (juntas) cuyos vértices coinciden con la cara → `remove_doubles`
  los suelda, `recalc_face_normals` voltea la cara y el bisel la tapa con el material 0 (adobe). Separar
  esos detalles 2 mm. Para buscarlo: leer COLOR_0 del GLB y ver qué color tiene las caras que miran arriba.
- **Sitios sin carga** (terminales) en una lista aparte del planeta (`planet.terminales`), no en
  `planet.puestos`, que la carga recorre entera.

**Herramientas**
- Los **heredoc largos de bash fallan** con comillas/apóstrofes («unexpected EOF»): escribir el
  código con la herramienta `Write` en el scratchpad y luego `cat` a su sitio, o editar con un
  `python - <<'EOF'` corto que haga `replace` con `assert`.
- **Render de vista previa:** el frente (-Z de Godot) es **+Y en Blender**; la cámara va en +Y para
  ver las fachadas. Usar `view_transform 'Standard'` con exposición -0.5 (AgX lo lava todo).
- En GDScript, **evitar la ñ en identificadores** (`_anade_malla`, no `_añade_malla`).

**Modelado**
- El **bisel por defecto (7 mm) no se ve**: el adobe necesita bisel gordo (0,2 m, 3 segmentos) solo en
  las aristas entre caras de barro (`objeto_blando`). En nieve: los bordes redondeados de nieve
  acumulada piden lo mismo.
- **Muros que se estrechan al subir:** los detalles (ventanas, manchas, vigas, bajantes) flotaban.
  Se colocan con `zf(y)` (la cara del muro a esa altura).
- **Desconchones en estrella** quedaban feos y encima de las puertas: contorno con dos armónicos
  (blando), placa casi a ras (7 mm) y una lista de `huecos` (puertas y ventanas) que se evitan.
- **Parabólicas como sombrillas:** hacer el plato inclinado de verdad (`plato()` con su eje).
- **Cartel de la terminal**: debe verse por las dos caras (se llega desde la pista y desde la plaza).

**Color y luz**
- Con el sol del juego **un albedo ≥ 0,5 sale blanco**. Factores ~0,72 para muros y lonas. En nieve
  será crítico: la nieve tiene que verse blanca **sin quemarse** (probar albedo ~0,6-0,7).
- El color de vértice exportado en lineal llega **en lineal** a Godot (comprobado): pasarlo tal cual
  a `ALBEDO`.
- **Luces solo de noche** (de día cuestan y no se ven): `_mira_el_sol()`.

**Rendimiento (lo más importante)**
- Primera versión: **60 → 36 fps**. Dos culpables:
  1. **Llamadas de dibujo:** cada pieza tenía 15-20 materiales. Solución: `_une_materiales`, que
     pasa todos los materiales lisos al **color de vértice** con un solo material `pb_barro`, y el
     shader `base_desierto.gdshader` con `color_vertice = true` (suciedad en el alfa). Sin gente,
     el pueblo pasó a costar 0 fps.
  2. **La gente** (cuerpos con esqueleto y ropa): máximo 6 paseantes y 8 puesteros, ocultos a más de
     48 m de la cámara, sin sombra a más de 22 m, y la ropa precargada en segundo plano.
- Resultado: **55-60 fps** de media (la calle con gente, ~50).

**Generador**
- **El mercado salía casi vacío:** el rectángulo que veda la calle tapaba los bordes donde van los
  puestos. Vedar **solo el carril del medio**.
- La pista (36 m) y el muelle deben caber en la plaza allanada (radio 44); el test lo comprueba.
- Generar todos los pueblos al arrancar cuesta ~150-220 ms por planeta; el plano va en caché
  (`planos` en `puestos.js`).

**Suelo**
- La **tierra pisada** (malla transparente sobre el terreno) no se veía: hacía falta
  `CULL_DISABLED`, subirla +0,12 m, y un color ni muy oscuro ni muy claro. En nieve será
  **nieve pisada / barro** (más gris y más oscura que la nieve).

**Interiores visitables (cantina y tienda, 13/10/2026)**
- **`_une_materiales` perdía los brillos:** `me.materials.clear()` deja todas las caras en el material 0, así
  que ventanas, faroles, neones y pantallas salían como barro. Ahora los índices se ponen DESPUÉS
  (`foreach_set("material_index")`). Comprobar en el GLB que salen varias primitivas (pb_barro + brillos).
- Un edificio que se visita es un `Bloque` con `hueco` (`_bloque_hueco`): muros con grueso, forjado y los
  huecos abiertos de verdad; lo de dentro va en otra pieza (`<pieza>_dentro`) que el cliente cuelga con la
  misma transformación y solo dibuja de cerca. Las ventanas al azar de `masa()` evitan los huecos.
- El generador ponía **barriles delante de la puerta**: vedar con `ocupa.marca` la entrada (y el mostrador)
  justo después de poner la pieza, sin consumir azar (el resto del pueblo no cambia).
- La cantina (14 m) **no cabía** antes del cruce en algunos «avanzado»: si no cabe en su calle, va a los
  frentes de la plaza (`pendientes`).
- **Rendimiento dentro:** las tragaperras repintaban su SubViewport y cambiaban 18 materiales en cada
  fotograma (4 máquinas = -25 fps). Ahora se pintan a 30 Hz girando y 4 Hz quietas, y las bombillas solo al
  cambiar de paso. La tele del pueblo va a 960x540, 20 Hz y sin monitores. Dentro, nada proyecta sombra.
- En los bancos de Blender, el color de vértice no se ve si el material no lee el atributo "Col".

**Interiores procedurales (13/10/2026)** — receta completa en la skill `interiores-bioma`.
- Al regenerar unas pocas piezas del kit de interior, los datos `interior` del kit.json se reemplazaban
  (enganches y teñibles perdidos): `genera_interior()` los mezcla.
- Una pieza con la huella descentrada (las cajas apiladas) salía de la sala: centra siempre el origen.
- La «tierra pisada» del pueblo (+0,12 m) tapaba el suelo de las salas: el suelo de dentro va `ALZA` arriba.
- La escalera de mano de una fachada se colaba dentro de la sala hueca: lo de fuera, por fuera.
- El suelo pieza a pieza hacía el plano enorme (150 baldosas por sala): solo se manda su estilo.
- La tele de la cantina monta un circuito entero en su mundo: solo se anima mientras se mira.
- Otra sesión cambió `tipo` a `ends_with("_cantina")` y las variantes `pb_cantina_b` dejaron de ser
  cantinas: usar `contains`. Ojo con los archivos compartidos entre sesiones.
- En bash, nunca metas comillas invertidas dentro de `python -c "..."`: las ejecuta como comandos.

**Tests**
- `server/tests/puestos.js` asumía la cubierta plana: tiene una rama `compruebaPueblo` para los pueblos.
- `cajas_en_juego.js` falla a veces a la primera («sin s_init») porque el servidor tarda en
  arrancar con los circuitos. Repetirlo.
- Los `.json` del kit entran solos en el paquete de la beta (export «Assets»). El kit del desierto
  pesa ~31 MB (color de vértice en float).

---

**Nieve (bases polares, 13/10/2026)** — lo que salió al hacer el segundo bioma
- **Ya hay dos estilos:** `Puestos.estiloDe(planeta, dir)` → `'desierto' | 'nieve' | null`, `p.estilo` en el
  puesto y `Pueblos.genera(..., {estilo})` despacha a `server/pueblos_nieve.js` (trazado propio). Los kits se
  juntan en `server/pueblo_kits.js` (pb_ + pn_); el cliente mezcla los dos kit.json y busca el GLB por prefijo
  (`RUTA_NIEVE`). Un tercer bioma: otro prefijo, otra carpeta, otra rama en `estiloDe`.
- **Trazado radial ⇒ giro libre.** Los módulos miran a la plataforma en cualquier ángulo: las piezas llevan
  `a` (rad, N→E, la misma cuenta que `r`) y los túneles `inc`. `Pueblos.cajasDe/anclasDe` giran con `a`
  (servidor: caja alineada que envuelve; cliente: `cajas_de` devuelve el giro y la CollisionShape se gira).
  La ocupación es una rejilla de 1 m que admite rectángulos girados.
- **La plataforma marcada como cuadrado** tapaba el arco y casi no salían módulos: márcala como CÍRCULO.
- **La cantina o la tienda no cabían** en el arco: se rehace el arco quitando un módulo (foto de la rejilla y
  vuelta atrás). 2000 planos: todos con las dos.
- **Cadena de cúpulas** que no cabe (rocas, radio): se reintenta con una cúpula menos.
- **«Polos» en planetas templados:** los puestos nunca pasan de |lat| 0,75, así que ninguno caía en la nieve.
  Ahora el puesto AVANZADO de un planeta con casquetes (snowLine < 1, ni helado ni árido) se busca en
  |lat| 0,80-0,95 con nieve (`sitioPolar`). Mueve ese puesto en esos planetas (p. ej. Rens II).
- **Bisel y rendimiento del kit:** el bisel blando sobre material `casco` en los TUBOS de las cúpulas dio
  40 000 caras por cúpula; las barras van en `blanco_tec` (sin bisel) y los vehículos con `bisel=0`.
- **Nombres `.001`:** si en la escena de Blender quedan objetos de una pasada anterior, el GLB sale como
  `pn_x.001.glb`. `construye_todo` borra antes los `pn_*`.
- **El shader de nieve aclara lo oscuro plano** (juntas de la losa, manchas): escarcha 0 en `pad` y
  `franja`, `variacion` 0,25. El alfa del color de vértice SÍ llega a Godot (comprobado en el GLB).
- **Heredocs:** también fallan con `python - <<'EOF'` largos que llevan `'''` y `\`; escribir el script con
  `Write` en el scratchpad y ejecutarlo.
- **Interiores con nieve encima:** el shader de nieve (y el polvo al pie) también caía sobre las tablas de
  la sala. Las piezas `_dentro` usan otro material único (`pn_unido_dentro`) y el cliente les pone un
  StandardMaterial3D con el color de vértice, sin nieve ni polvo.
- **El terreno asomaba por el suelo de la cantina:** las piezas se asientan 8 cm por debajo de la cota media;
  una sala con el suelo a 7,5 cm queda por debajo del terreno. La cantina y la tienda van a la cota MÁS ALTA
  de su huella (+2 cm) con zócalo donde baja. (Ojo: el desierto asienta sus locales igual que antes.)
- **Banco:** `NIEVE=1 PUEBLO=dia ...` = base polar de Rens II (de noche: la aurora); `NIEVE=gen` = planeta
  helado del sistema generado G-1_-4 (deja `galaxia.json` con el sistema visitado), colonia a pleno sol. Las
  fotos de dentro de la cantina tienen posiciones propias para `pn_` (la sala es más estrecha).

**Templado (16/10/2026)** — tercer bioma: tres maneras de pueblo segun el SITIO
- **Estilo `templado`** (solo `perfil.familia === 'templado'`): `estiloDe` devuelve `'templado'` donde no hay nieve.
  Generador propio `server/pueblos_templado.js` (reusa `Ocupa`, `rng`, `mirando`, `cuarto`, `anclas` de
  `pueblos_nieve.js`), kit `tools/blender_pueblo_templado_kit.py` (prefijo `pt_`, carpeta `pueblo_templado`, exec del
  kit de la NIEVE para heredar rover, rocas facetadas, `rect_redondo`, `muro_huecos`...). Cliente: el mismo
  `PuebloDesierto.gd` con `es_templado()`, `RUTA_TEMPLADO`, `pt_unido` y barro al pie (`color_polvo`).
- **Tres maneras** (`plano.manera`): `bosque` (cabañas modulares en corro), `costa` (agua a < ~118 m: casas encaladas,
  embarcaderos, barcas, plataforma de celosia sobre el agua, palafitos) y `ladera` (desnivel > 9 m a 72-96 m: casas de
  piedra escalonadas cuesta arriba). Se genera en un marco CANONICO con lo especial al norte y al final se gira un
  numero entero de cuartos (`q`): asi las bahias y el muelle siguen alineados con los ejes.
- **Los puestos nunca caian cerca del agua**: `generaPuestos` busca lo llano y lejos de la costa (`anyWater` a 70 m y a la
  huella). `sitiosCosteros` lleva los dos puertos industriales (huecos 1 y 6) a la orilla. **Ojo:** `surfaceExtremes`
  da `anyWater` con un MARGEN sobre el mar: sitios "costeros" sin agua de verdad. Se exige fondo real (> 0,6 m) a
  78-114 m (`aguaCerca`). Esto MUEVE esos puestos en los templados que ya existian.
- **`suelo()` sobre el mar devuelve la lamina del agua** (`planetSurfaceRadius` con `max(h, mar)`); para saber si hay
  agua, `aguaPueblo(p)` (profundidad con el terreno desnudo y el mismo allanado), opcion `agua` del generador.
- **Arco de casas:** el angulo de cada casa se mide en el radio de su FACHADA (el lado de la plataforma), no en el del
  centro; si no, las esquinas de dos vecinas se pisan (la cantina y la tienda juntas no cabian: 35 de 62 pueblos sin
  alguna). Arco maximo 116 grados (al este el almacen, al oeste el muelle y la terminal) y los dos locales en MEDIO.
- **Test de flotar con giro libre:** `tests/puestos.js` mide las esquinas de la huella en cuartos de vuelta; en ladera
  fuerte quedan mas bajas que las de verdad. `asienta` baja el zocalo tambien hasta esas esquinas.
- **El oleaje del mar del cliente tapaba los embarcaderos**: van 0,6 m por encima de la lamina en calma.
- **En el juego:** el cristal de invernadero con alfa 0,32 no se veia (0,55); ventanas con emision 3,2 salian blancas de
  dia (1,3); la piedra gris a 0,55 salia casi blanca (0,45).
- **Bancos:** vista sin juego `node server/tests/pueblo_templado_prueba.js <json> bosque|costa|ladera [n]` + por el MCP
  `PLANO=...; exec(tools/blender_pueblo_templado_vista.py)` (terreno real con su agua, giro libre); piezas sueltas con
  `tools/blender_kit_vista.py` (VISTA = {piezas, salida, cam}). Banco real: `TEMPLADO=bosque|costa|ladera PUEBLO=dia
  SCRIPT=pueblo_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`.
- **Rendimiento:** el pueblo sin gente no cuesta (56 fps de media, las tomas aereas cuestan lo mismo sin pueblo); la
  gente si: 4 paseantes como en la nieve. Medido: 52 fps fuera (bosque), 50 costa, 58 ladera; 46 dentro.

**Interior de madera del templado (16/10/2026)** — kit `pti_` propio para `pt_cantina` y `pt_tienda`
- **Laminas del usuario (4):** cabaña de tablas anchas con chimenea de piedra y ventanal geodesico; salon con consola,
  ventanal ancho, sofa en L y tira de luz; dormitorio de tablas y paneles blancos con remaches, ojo de buey, baldas con
  plantas y mapa; sala con porticos naranjas. De ahi salieron las 53 piezas de
  `tools/blender_pueblo_interior_templado_kit.py` (exec del kit del templado; exporta a `client/assets/pueblo_templado`
  y mezcla `pti_*` e `interior` en su kit.json). Sin animales ni nombres de nada conocido.
- **Generador:** `server/interiores.js` despacha por prefijo: `pt_*` → `cascaronMadera` + `cantinaMadera`/`tiendaMadera`
  con `PALETAS_TEMPLADO` (6: madera de las paredes, paneles, acento de los porticos, tapiceria, telas) y
  `SUELOS_TEMPLADO` (tablas, tablon ancho, damero). Lo del desierto no cambia (ni su azar).
- **Paredes de tablas teñibles:** `pti_tablas` es 1 x 1 m con 3 tablas en neutros; el generador la reparte en losetas de
  <= 2 m de ancho y ~1 m de alto (si se estira una sola pieza a toda la pared, las tablas salen de 1,2 m de alto y las
  testas de 13 m). Lo mismo con `pti_panel` (una pared blanca en el 45 %) y el techo (`pti_cielo` de 2 x 2 m). Todo lo
  que va contra la pared se pone `FORRO` (3,5 cm) fuera, delante de las tablas.
- **Orden de la cantina** (si no, lo grande no cabe): barra → tele (mejor en un costado) → tragaperras en la pared de la
  puerta → fuego (chimenea con sofa, mesa baja, alfombra, sillones y leña; o estufa con dos sillones; o la estufa sola) →
  ventanal (si no cabe el grande, ojo de buey) → las tragaperras que falten → porticos → mesas → adornos → lamparas. Con
  los porticos al principio se comian la pared de la puerta y faltaban tragaperras; ahora se buscan al final en las dos
  direcciones (salen en ~15 %). Las mesas, si no caben con 4 sillas, con 2 en menos fondo.
- **Las piezas giradas un cuarto salen de la sala** si van pegadas a la pared (la leña junto al fuego): cuenta el
  fondo con la huella girada.
- **Ventanales con vistas:** un cañon de dia en capas (cielo, sierras, riscos, puentes colgantes, pinos, casas) con
  materiales con emision propia, dentro de un cajon de 0,3-0,4 m que sale de la pared; el marco tapa hasta el borde
  (`a_rect`: los vertices del contorno se llevan al rectangulo, con una esquina en cada diagonal). Las sierras se salian
  del cajon: recortarlas al ancho.
- **Juntar los kits de interior:** `pueblo_kits.js` y `PuebloDesierto.kit()` mezclaban `interior` con
  `Object.assign`/`merge`: el `enganche` y los `tenibles` del templado borraban los del desierto. Ahora se juntan aparte.
  `PuebloDesierto.malla()` busca en `pueblo_templado` todo lo que empieza por `pt` (pt_ y pti_), y `genera_todo()` del
  kit de fuera conserva lo `pti_` del kit.json.
- **Blender:** si se monta una escena aparte para revisar las piezas y se exporta con ella activa, el GLB se lleva
  objetos ajenos (`pt_dig_9`): volver a la escena original y deseleccionar todo antes de `genera_interior()`.
- **Paredes de ladrillo y suelo de baldosa:** el bisel de 8 mm que `objeto_blando` pone en TODAS las aristas marcaba cada
  borde de loseta (y los parches de 1 m del suelo). Las piezas que van en losetas (`pti_tablas`, `pti_cielo`, suelos) se
  hacen con `objeto_liso` (sin bisel): empalman sin junta y pesan 4 veces menos. Ademas pocas testas por tabla (15 %) y
  tablas del suelo enteras de lado a lado.
- **Vistas quemadas:** con emision 1,1 el cielo del ventanal salia blanco en el juego; 0,4-0,45 el cielo y 0,2-0,3 lo demas.
- **Bancos:** `node server/tests/interiores.js` (ahora tambien `pt_cantina` y `pt_tienda`: fuego, ventanales, paletas,
  suelos y todas las piezas usadas), `node server/tests/locales_pueblo_en_juego.js` y el banco real
  `TEMPLADO=bosque PUEBLO=dia|colonia SCRIPT=pueblo_real ...` (dos pueblos distintos). Medido (17/10/2026, con otras
  sesiones en la maquina): 56 fps fuera; dentro 46 (deposito) y 45 (colonia) de media; la tienda 44-60, la cantina 35-47
  (lo mas bajo, mirando la tele o hacia la puerta con la calle detras). Capturas en `docs/capturas/interior_templado`.

**Exotico (17/10/2026)** — cuarto bioma: el pantano alienigena de setas luminosas
- **Estilo `exotico`** (solo `perfil.familia === 'exotico'`): `estiloDe` devuelve `'exotico'` donde no hay nieve.
  Generador `server/pueblos_exotico.js` (copia el corro del templado-bosque; reusa `Templado.sitio`), kit
  `tools/blender_pueblo_exotico_kit.py` (prefijo `pe_`, carpeta `pueblo_exotico`, hace exec del kit del TEMPLADO,
  que a su vez hace el de la nieve y el del desierto). Cliente: `PuebloDesierto.gd` con `es_exotico()`,
  `RUTA_EXOTICO`, `pe_unido`, barro oscuro al pie y LUCIERNAGAS (un GPUParticles3D en anillo, solo de noche).
  Cantina y tienda: mismas medidas y anclas que las del templado, y de momento su interior de madera
  (`interiores.js`: `pe_` cuenta como madera).
- **12 laminas** (5 de interiores, para la siguiente tanda con la skill `interiores-bioma`): modulos blancos
  achaflanados con remates naranjas, plataforma con anillo ambar, setas gigantes (cian, verde, morada, roja con
  lunares), cipreses con musgo colgante que brilla, pinos morados, cristales, pasarelas de tablas, palafitos,
  casetas de chapa oxidada con tuberias naranjas.
- **La costa de los exoticos es SIEMPRE un acantilado**: en 40 sitios costeros, la plaza quedaba 24-115 m por
  encima del agua. Un «pantano junto al mar» ponia las pasarelas 70 m mas abajo, sueltas. `sitio()` exige ahora
  la lamina del agua a menos de 8 m de la plaza (casi nunca pasa). El agua de las laminas sale de CHARCAS
  (`pe_charca_a/b/c`, agua oscura y brillante, orilla de barro, nenufares, juncos) en el anillo llano de la plaza
  (35-40 m, detras del corro) y, las grandes, fuera donde el terreno es llano (< 0,3 m de desnivel). En la mitad
  de los pueblos, uno o dos palafitos metidos en su charca (`manera: 'pantano'`; si no, `'claro'`).
- **El corro se quedaba en 3 edificios**: los modulos (8-15 m) no caben en el arco norte de 116 grados con la
  cantina y la tienda. Los que faltan cierran el corro por el SUR, en dos arcos (216-259 y 281-324 grados).
- **Ventanas apagadas en el render**: el cristal estaba DENTRO de la placa del marco (que es maciza). El cristal
  va por fuera del marco (-0,055 a -0,07).
- **Setas**: con el sombrero chato no se veia la cara de abajo encendida desde el suelo; el borde (el primer anillo
  del sombrero) va del color del brillo y los pies mas gordos (r*0,2).
- **Banco de vista**: `tools/blender_pueblo_templado_vista.py` acepta `KIT_RUTA`, `UNIDO`, `SUELO_COLOR` y `NOCHE`;
  `tools/blender_kit_vista.py` acepta `cielo`, `cielo_fuerza`, `sol` y `exposicion` (vistas de noche para ver lo
  que brilla). Plano: `node server/tests/pueblo_exotico_prueba.js <json> claro|pantano [n]`.
- **Tests y banco**: `server/tests/puestos.js` lleva un planeta exotico (receta 4); `PUEBLO=exotico node
  server/tests/cajas_en_juego.js`; banco real `EXOTICO=claro|pantano PUEBLO=dia SCRIPT=pueblo_real VENTANA=1
  FOTOS=<dir> node server/tests/carga_cliente_real.js`. Medido: 59 fps de media fuera (con vida), 52 dentro.
- **Pendiente: el peso del plano.** «el puesto con su plano pesa poco» (< 40 KB) FALLA en los templados y en los
  exoticos (40-44 KB): el interior de madera son ~23 KB de los dos locales.

**Interior propio del exotico (17/10/2026)** — kit `pei_` para `pe_cantina` y `pe_tienda`
- **Mismos papeles que el `pti_`, otro aspecto.** `tools/blender_pueblo_interior_exotico_kit.py` (exec del kit de interior
  del templado) hace una pieza `pei_` por cada `pti_`, con la MISMA huella, enganche y anclas. En `server/interiores.js`
  las funciones de madera (`cascaronMadera`, `cantinaMadera`, `tiendaMadera`...) pasan cada nombre por `N()`: con
  `EXO` (lo pone `genera` para `pe_*`) `pti_x` -> `pei_x`, salvo `MAPA_EXOTICO` (chimenea -> `pei_terrario` de setas,
  estufa -> `pei_capsula` de laboratorio, leña -> `pei_maceta_cristal`, ventanal geodesico -> `pei_ventanal_oct`,
  estanteria de herramientas -> `pei_estanteria_cultivo`). Paletas `PALETAS_EXOTICO` (6) y `SUELOS_EXOTICO` (3). El
  templado da EXACTAMENTE lo mismo que antes (md5 de 316 interiores igual). Para un bioma nuevo con la misma
  distribucion basta otro kit con los mismos papeles y otra entrada en `N()`.
- **Paredes al reves que el templado:** todo de paneles blancos y, a veces, UNA pared de tablas (el camarote):
  `panel = EXO ? p.id !== conPaneles : ...` (sin gastar azar de mas).
- **Cliente:** `PuebloDesierto.malla()` manda a `pueblo_exotico` todo lo que empieza por `pe` (pe_ y pei_).
- **Demasiado blanco en el juego:** paneles a `#f0` + tiras de luz a 4,5 quemaban la sala. Paneles `#d2-#da`, el blanco de
  los muebles con factor 0,64 y las tiras a 3,0.
- **Un suelo con una raya por parche** (el cliente embaldosa la sala con el parche de 1 m) pinta la raya CADA METRO: en
  los suelos, solo juntas.
- **Las vistas** de los ventanales son el pantano DE NOCHE (como las laminas) aunque fuera sea de dia.
- Medido (banco real, dos pueblos): 58 fps fuera, 48-49 dentro (la cantina 36-48, como el templado).

**Mar (17/10/2026)** — quinto «bioma»: asentamientos FLOTANTES en mar abierto (17 laminas del usuario)
- **No sustituyen puestos: se AÑADEN.** `puestos.js sitiosMarinos` busca 1-2 sitios con agua de verdad (`Mar.tieneMar`: ni lava
  ni gaseosos; tampoco los helados) a <= 0,75 de latitud, 8 m de fondo en el centro y 5 m hasta 128 m, lo mas cerca de la
  ciudad. Van DETRAS de los diez de tierra (`_puesto_10`, `_puesto_11`): los que habia no cambian de id ni de sitio. Tipos
  `TIPOS_MAR` (colonia «Mercado Flotante», puerto_industrial «Puerto Flotante»), con la economia de su tipo. Cuesta 12-19 ms.
- **El origen del puesto es la CUBIERTA**: `hazPuebloMar` pone `deckRadius` = lamina del mar + `CUBIERTA` (2,2 m). En el
  generador (`server/pueblos_mar.js`) todo esta en y = 0 y el agua en calma en y = -2,2; los barcos a -2,2. Sin relieve, sin
  suelo() ni cuartos de vuelta finales (el mar no tiene un lado especial).
- **Lo que se pisa son PLATAFORMAS, no un allanado**: `plano.plataformas` (el circulo del centro y los hexagonos) -> `p.allanados`
  (una entrada por plataforma, con `mar: true`; los hexagonos con `hex` = ejes ex/ez del puesto). `Viviendas.sueloCasas` y
  `NetworkManager.nivela_casas` miden la distancia HEXAGONAL (`max(|z|, |x cos30 ± z/2|)`, vertice en +X) y talud de 0,15 m;
  `PlanetSurface.set_casas` se SALTA las `mar` (no hay que levantar el terreno bajo el agua). Las pasarelas y los muelles se
  pisan por su COLISION: sobre el agua el piloto ya usa `is_on_floor()` (`_es_agua`), y su cara de arriba esta en y = 0.
  - Con un circulo por isla y talud largo el piloto se hundia en la plataforma en las esquinas (el «snap» del talud lo baja
    a la fuerza) o andaba sobre el aire: por eso hexagonos de verdad y talud minimo.
- **Panal de hexagonos sin giro**: todos con un vertice en +X; sus caras miran a 30, 90, 150... grados, y las islas del anillo
  van en esas direcciones, cada una con una cara de frente a la plataforma (como la lamina 17). Barrios por tipo (`TIPOS`):
  locales (cantina + tienda), mercado, casas, puerto, almacen, jardin, energia; fuera, muelles con barcas, islotes y pasarelas
  entre islas vecinas.
- **El kit** (`tools/blender_pueblo_mar_kit.py`, prefijo `pm_`, 96 piezas, ~31 MB, carpeta `pueblo_mar`) hace exec del kit
  EXOTICO y reutiliza sus modulos blancos y naranjas, cantina, tienda, terminal, almacen, ranura y bahia (`adapta`). Propias:
  plataformas (`cuerpo_plataforma`: costado blanco, franja naranja, banda gris en la flotacion, defensas, bolardos), edificios de
  esquinas redondas con cornisa naranja y ventanas azules corridas, tenderetes (fruta, pescado, telas, tarros), carpas, gruas de
  portico/columna/torre, pilas de contenedores, barcos (`casco_barco`), dron. Vista sin juego:
  `node server/tests/pueblo_mar_prueba.js <json> [tipo] [semilla]` + por el MCP `PLANO=...; exec(tools/blender_pueblo_mar_vista.py)`
  (copias de las piezas YA construidas en la escena; el mar a -2,2).
- **Interior**: cantina y tienda son las del exotico (mismas medidas y anclas): `interiores.js` trata `pm_` como `pe_` (EXO,
  kit `pei_`). Los regex de locales pasan a `p[bntem]_`. Pendiente: un interior propio con las laminas 2-6 y 16.
- **El plano pesaba > 40 KB**: 62 barandillas de 4 m y 38 tramos de pasarela de 2 m. Ahora una barandilla por cara de isla
  (`pm_baranda_g/m/p/j`) y tramos de 6 m (`pm_pasarela_6`).
- **El test de «ninguna pieza flota»** media las esquinas en cuartos de vuelta: las piezas del mar giran libre y no llevan
  zocalo, asi que mide su giro real (`/^pm_/`), y se salta plataformas, pasarelas, muelles y barcos (van sobre el agua).
- **Las cajas del casco** llegaban a y = 0 y «tapaban» la terminal y la pista: bajan a -0,3. La terminal, en cuartos de vuelta
  (con giro libre su caja envolvente tapa el sitio del piloto).
- **La cascara del allanado no es el plano**: a 30 m del centro cae x^2/2R (6 cm en los planetas de prueba de 7 km). Las
  ranuras, bahias y la terminal llevan esa caida (`opciones.radioCubierta`).
- **El naranja salia color melocoton**: el shader pone el polvo de 0 a ~3 m del ORIGEN de la pieza y en las plataformas todo esta
  por debajo. `base_desierto.gdshader` tiene `pie_desde` (0 por defecto): en el mar -2,6, el salitre queda en la flotacion.
  Ademas el blanco a 0,64 de albedo se quemaba: `casco_m` a 0,84 x 0,7.
- **El oleaje se calma** dentro del asentamiento (sus plataformas son fijas y su cubierta va a 2,2 m): REMANSOS en
  `OlasMar.gd` (`pon_remanso`, `calma`: x0,15 dentro del radio, entero 70 m mas alla) que pone `PuestosCarga` al montar el
  pueblo; `OceanoGerstner._cascos` pasa los dos mas cercanos al shader (`remanso_n/c/r` en `planet_biomes.gdshader`, misma cuenta).
- **Cliente**: `PuebloDesierto.gd` con `es_mar()`, `RUTA_MAR`, `pm_unido`; los barcos atracados se mecen (transformada de la
  MultiMesh); la vida va a la altura de su RUTA (el suelo sobre una pasarela seria el agua); `vida.barcos` (lanchas por los
  canales a 0, 60... grados) y `vida.drones` van por `_crea_trineo(t, clase)`.
- **La nave se posaba MEDIO HUNDIDA en la plataforma**: `juego/bucle.js` daba la nave por `amarizada` con solo mirar si debajo
  habia mar, y el cliente la bajaba a su linea de flotacion. Ahora no amariza si el suelo (`getGroundRadius`) queda por encima
  de la lamina (`Mar.radioMar` + 0,5). Test `node server/tests/posa_plataforma_mar.js` (centro, isla y el agua de al lado).
  `c_prueba_tp` (solo bancos) cancela tambien el `climbMode` de un despegue.
- **Bancos**: `PUEBLO=mar node server/tests/cajas_en_juego.js`; banco real `FLOTANTE=1|mercado|puerto PUEBLO=dia SCRIPT=pueblo_real
  VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js` (tomas propias del mar en `pueblo_real.gd`). Medido: 57 fps fuera
  (57 tambien SIN_PUEBLOS: no cuesta), 53 el puerto, 48 dentro de la cantina y la tienda. Capturas en `docs/capturas/pueblo_mar`.

## 5. Lo que cambia con la nieve (para pensar con las láminas nuevas)

- **Arquitectura:** depende de las láminas (piedra y madera, tejados a dos aguas, cúpulas,
  prefabricados…). Si hay **tejados inclinados**, las anclas `techo` (azoteas planas) no sirven igual:
  definir otras (chimeneas, antenas en el caballete).
- **Nieve acumulada:** capas blancas sobre tejados, alféizares, toldos, cajas y barriles (geometría
  en el kit, no en el shader), carámbanos y ventisqueros al pie de las fachadas.
- **Shader:** `base_desierto.gdshader` pone polvo al pie y arena encima; para la nieve hace falta
  una variante (`pueblo_nieve.gdshader`?) con nieve en las caras que miran arriba y escarcha al pie.
- **Luz:** ventanas cálidas encendidas siempre (o con más peso), humo de chimeneas (`humo` en
  `BaseDesierto.gd` sirve de ejemplo), farolillos.
- **Ropa de la gente:** atuendos de abrigo (revisar `res://personaje/godot/conjuntos`).
- **Atrezzo por tipo:** sustituir las palmeras y los huertos (colonia) por invernaderos, pinos o
  depósitos calefactados; los trineos de carga pueden ir con patines.
- **Terreno:** cuidado con el mar helado (banquisa) y las pendientes; el sitio lo elige
  `generaPuestos` (la loma más llana).

---

## 6. Hecho = …

- Cada puesto de carga de un planeta helado es un pueblo distinto, con la terminal, el muelle y las
  bahías funcionando.
- Todos los tests en TODO CORRECTO.
- Capturas del banco real enviadas al usuario, y 55-60 fps en el banco.
- La memoria actualizada (`pueblos-desierto.md` o un `pueblos-nieve.md` nuevo).
