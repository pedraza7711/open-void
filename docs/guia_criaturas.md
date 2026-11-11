# Guía: criaturas animadas (de la referencia al juego)

Cómo se hizo el **yermón** (bestia lanuda de manada, tamaño elefante) y cómo repetirlo con
otra criatura sin volver a descubrir los problemas. Todo sale de scripts que se pueden volver a
ejecutar: nada se modela ni se anima a mano.

| Fase | Archivo | Qué sale |
|---|---|---|
| 1. Modelo | `blender/yermon.py` + `yermon_sdf.py` + `yermon_pelo.py` | cuerpo, cuernos, ojos y pelo; fotos de revisión |
| 2. Rig y pesos | `blender/yermon_rig.py` | esqueleto, IK de patas, pesos, párpados, mandíbula, banco de poses |
| 3. Animación | `blender/yermon_anim.py` + `yermon_acciones.py` + `yermon_animar.py` | acciones, árbitro y vídeos |
| 4. Godot | ver la sección final | glb, escena, IA de manada |

```bash
E:/BLENDER/blender.exe -b --python blender/yermon.py -- fotos poses   # modelo + rig + fotos (~40 s)
E:/BLENDER/blender.exe -b blender/yermon.blend --python blender/yermon_animar.py -- [solo=a,b] [videos]
python tools/hoja_fotos.py salida.jpg 4 foto1.png foto2.png ...       # hoja de contactos
```

`yermon.py` regenera el `.blend` desde cero y **borra las acciones**: después siempre hay que
volver a pasar `yermon_animar.py`.

---

## 0. Antes de empezar

- **Nada de franquicias** (memoria `sin-nombres-de-franquicias`). Si la referencia es de una IP,
  se hace una criatura propia con el mismo espíritu. Hay que cambiar lo que la delata (en el
  yermón: la forma de los cuernos, la boca y la cola) y ponerle nombre propio.
- **Pregunta** si es montable, dónde vive (biomas, clima) y si va en manadas. Cambia el rig: una
  montura necesita un hueso de silla.
- Justifica cada rasgo por el entorno. Por ejemplo: joroba para guardar grasa, nariz abultada
  para filtrar el polvo y el frío, orejas pequeñas, faldón de lana para el frío. Así el diseño se
  sostiene y no parece una copia.
- **El usuario lo sigue desde el móvil:** en cada fase manda capturas y vídeos con
  `SendUserFile`, y espera su visto bueno antes de pasar a la siguiente.

## 1. Modelo

### El cuerpo es un campo de distancias (SDF), no metabolas

- `Campo(lo, hi, h)` define la rejilla. Las piezas son `elipse(c, r, rot, k)`,
  `cono(a, b, ra, rb, k)`, `cadena(...)` y `arrugas(...)`. Cada unión lleva su radio de fusión
  `k`, y `resta=True` vacía (fosas nasales, cuencas de los ojos).
- La superficie sale de `malla()` (naive surface nets en numpy, que ya da quads).
- **Metabolas: no.** Dan globos pegados.
- **Voxel remesh: no.** Con esta malla produce una cáscara doble.
- **QuadriFlow:** se niega aunque la malla sea estanca.
- **Fallo ya resuelto:** la aproximación del elipsoide valía 0 en el centro de la pieza y creaba
  burbujas internas. Dentro se usa `(k0-1)*min(r)`.
- **Dos mallas del mismo campo:**
  - La **baja** (h=0.07, unas 14.000 caras) es la que se anima. Se relaja con `smooth_vert` y se
    encoge sobre la alta con un Shrinkwrap.
  - La **alta** (h=0.022) solo sirve para hornear el detalle.
- Deja el campo con margen bajo el suelo (`lo.z = -0.2`). Si no, las suelas salen abiertas.
- `solo_isla_mayor()` quita los restos sueltos.

### Proporciones

- Ponles números reales: el yermón mide 3,3 m a la cruz, con la panza a 1,35 m y la cabeza baja.
- La cabeza de un herbívoro grande es **grande**: la primera versión parecía un cerdito de frente.
- Revisa siempre frente, lado, tres cuartos y un primer plano de la cabeza.

### Pelo en tarjetas (`yermon_pelo.py`)

- Cada tarjeta es una tira de 4 tramos que nace 3,5 cm dentro de la piel.
- **Largo por zona** (`largo(P, N)`): melena, barba, faldón hasta media pata, corto en patas y
  grupa, nada en la nariz. Donde nace un casco o un cuerno, se excluye.
- **Caída pegada a la piel:** se proyecta la dirección de caída sobre el plano tangente. Si no,
  en el lomo "hacia abajo" apunta dentro del cuerpo y el pelo desaparece. Donde la piel ya mira
  abajo, cae libre.
- En lo alto se peina con **raya en el espinazo** (cada lado hacia fuera) y el pelo largo se
  despega poco. Si no, la melena sale de punta.
- Las normales de la tarjeta son las de la piel en su raíz (normales personalizadas), así que el
  pelo se ilumina como un volumen.
- El tono va por tarjeta en el color de vértice "Col", con una capa más clara en la cruz.
- **Atlas de mechones** generado en numpy (4 variantes). Hay que cuidar la orientación: la fila
  0 del array es la punta y Blender guarda la fila 0 abajo, así que v=0 es la punta y v=1 la
  raíz, **sin voltear**. Si se voltea, la raíz oscura queda en la punta y se ven bloques. La
  raíz entra fundida en el alfa.
- Unas 4.200 tarjetas, 34.000 triángulos.

### Color

- **Los colores van en lineal:** el pelo es `(0.16, 0.10, 0.055)`, que en el render sale
  marrón medio. Valores tipo sRGB salen lavados.
- La piel lleva un color de vértice "Piel" con transiciones suaves (bajo el pelo, nariz desnuda,
  uñas). Un material por zona dejaba bordes en escalera.
- Todo lo que use el material de piel necesita su atributo "Piel": un párpado sin él salía negro.

## 2. Rig y pesos

### Dos capas de huesos

- **De deformación:** 51 en el yermón. Son los únicos que van a Godot.
- **De control:** controles de pie y polos, solo para Blender.
- **raiz → centro → cadera.**
  - La **raíz** solo lleva el avance y el giro sobre el suelo: es el root motion en Godot.
  - El **centro** vuelca o levanta el cuerpo entero (muerte, apoyo en el suelo) sin mover el
    nodo del juego.
  - Los controles y los polos cuelgan del centro.
- **Ejes:** todos los huesos con la X local lateral. Para los horizontales,
  `align_roll(Z arriba)`; para los verticales, `align_roll(Y delante)`. Así doblar es siempre
  girar en X.
- **Lados:** si la criatura mira a +Y, **su izquierda es -X** (`LADOS = (("L",-1),("R",1))`).

### Patas

- IK de 2 huesos (húmero y antebrazo, o muslo y tibia) con `use_tail`. El objetivo es la cabeza
  del control, que está en el tobillo.
- El pie copia la rotación del control.
- **Polos en el plano de la pata:** `codo + (codo - mitad(cadera, tobillo)) * 1.2`. El ángulo
  del polo se busca solo (barrido de 5° y luego de 0.1°) hasta que el desvío en reposo es 0. Si
  el polo queda fuera del plano, la pata se tuerce unos 4°.
- **Flexiona las patas en reposo**: alrededor del 90 % de su largo. Con el yermón al 99 % no
  quedaba juego y, al caminar, el cuerpo tenía que bajar 22 cm para que el pie llegara. El codo
  va algo detrás de la columna de la pata y la rodilla algo delante.

### Cabeza

- **Mandíbula como pieza propia** (más fina, h=0.026), con una cavidad oscura dentro de la
  cabeza. Con la malla de 7 cm la comisura no existe y al abrir la boca se arrastraba media cara.
  La unión queda bajo la barba.
- **Párpados de casquete:** media esfera algo mayor que el ojo. Si el ojo mira de lado (como en
  una vaca), giran en **Y** (eje delante-atrás), no en X. Abierto: superior a -55·s e inferior a
  +70·s. `parpadeo()` los cierra a 20° bajo el ecuador.
- **Huesos de muelle:** faldón ×6 y barba (solo pelo), joroba y panza (parte del peso de la
  piel). No reciben pesos automáticos: se apagan durante el `ARMATURE_AUTO` (`SIN_PIEL`).

### Pesos

- `parent_set(type='ARMATURE_AUTO')` funciona sin interfaz con `temp_override`.
- **Los operadores de pesos** (smooth, limit, normalize) **fallan sin interfaz**: se hacen en
  numpy con `suavizar_pesos` y `limitar_pesos`. Godot usa 4 huesos por vértice.
- **Pelo:** cada tarjeta copia los pesos de la piel en su raíz (baricéntricas sobre la malla
  baja), y la tarjeta entera igual para que no se estire. Las largas pasan hacia la punta a su
  hueso de muelle.
- Cuernos, ojos, párpados y boca son rígidos, cada uno con su hueso.

### Banco de poses

- `-- poses` saca cada pose dos veces: con pelo (`pose_*`) y **sin pelo** (`piel_*`). El pelo
  tapa los defectos de la piel.
- Mira pastar, mirar a un lado, bramido, paso largo, mano levantada, tumbado y torcido.

## 3. Animación

### Motor de pasos (`Marcha` + `pose_marcha`)

- **Fases por pie:** de 0 a `apoyo` el pie está apoyado y de `apoyo` a 1 en el aire.
- **La huella se predice con la trayectoria de la raíz:** el pie se planta donde estará bajo el
  cuerpo a mitad de su apoyo. Así vale igual para andar recto que para girar en el sitio
  (`raiz_recta(v)`, `raiz_giro(°/s)`), y en apoyo el pie **no patina por construcción**.
- **Despegue:** el pie rueda sobre la punta. En el aire se dobla (-55 a -85°), pero con
  holgura: la suela nunca baja del arco.
- **Orden de pisadas:**
  - Paso y ambladura: el del elefante (trasera izquierda, delantera izquierda, trasera derecha,
    delantera derecha).
  - Galope pesado: las traseras casi juntas y luego las manos.
- **El cuerpo responde a la carga de cada pata:** la cadera y la cruz suben al andar (bóveda) o
  bajan al correr (rebote), hay vaivén hacia el apoyo y la cadera cae del lado que vuela. El
  cuello compensa y la cabeza cabecea con retraso. La **escápula** acompaña a la mano.
- **Correcciones continuas** (dependen solo de la pose, así que no tiemblan):
  - `bajar_si_no_alcanza()`: si el tobillo queda fuera del 96,5 % del largo de la pata, baja la
    cadera o inclina el lomo lo justo.
  - `apoyar_en_el_suelo()`: en las acciones que tocan el suelo, sube el centro si la piel pasa de
    5 cm bajo el suelo.

### Acciones con poses clave (`yermon_acciones.py`)

- `Curva` (Catmull-Rom) pasa por cada clave sin frenar en ella. Con `periodo` hace un bucle.
- **Capas de vida:** respiración, parpadeos, orejazos y coletazos. Los parpadeos van al girar
  la cabeza (como los animales).
- **Anticipación:** baja la cabeza antes de bramar. **Orden real:** se levanta con la grupa
  primero, como el ganado.
- La muerte vuelca con el hueso **centro** alrededor del centro del cuerpo, no de la raíz.

### Muelles (`Toma.muelles`)

- Lo secundario (cola, orejas, faldón, barba, joroba, panza) **no se anima: se simula** sobre lo
  ya grabado, por niveles (padre antes que hijo).
- En la cola, la rigidez baja hacia la punta y la onda da el látigo.
- **En los ciclos se simulan 3 vueltas** y se queda la última, para que el final enlace. Las
  tomas sueltas arrancan con 15 fotogramas quietos.
- Con las mallas apagadas (`show_viewport=False`), evaluar el rig cuesta menos de 1 ms.

### Acciones de Blender 5

- Las acciones van con slots: las curvas se escriben con `act.fcurve_ensure_for_datablock(...)`
  y `keyframe_points.foreach_set("co", ...)`. `action.fcurves` ya no existe.
- Los canales quietos se guardan con 1 clave.
- `act["ciclo"]` marca los bucles. Se guarda el fotograma n (que es igual al 0) para el root
  motion.

### Árbitro y revisión

- `arbitro()` comprueba tres cosas:
  - Que la pata llegue a su control: si no llega, el pie patina.
  - Que la suela no baje del suelo.
  - En las acciones de suelo, que la piel no se hunda: mide el punto más bajo de la malla
    evaluada.
- Pásalo **siempre** y no mandes nada con avisos. En el yermón detectó la cadera que bajaba
  22 cm, el cuerpo hundido 42 cm al volcar y las patas metidas en el suelo.
- **Vídeos:** EEVEE a 800×520 y 16 muestras, unos 0,25 s por fotograma con pelo. La cámara sigue
  a la raíz. En las marchas se renderizan 2 vueltas para ver el enlace. Se montan con el ffmpeg
  del sistema (este Blender no tiene salida FFMPEG).
- Antes de mandar nada, revísalo en hojas de 8 fotogramas con `hoja_fotos.py`.

## 4. Godot

### Exportar (`blender/yermon_exportar.py`, sin guardar el .blend)

- `export_def_bones=True` lleva solo los huesos de deformación, y `export_force_sampling=True`
  hornea la IK.
- `export_animation_mode='ACTIONS'` exporta todas las acciones del rig.
- **Pon la escena a 30 fps** antes de exportar. Estaba a 24 y todas las animaciones salían un
  25 % más largas, con las marchas lentas.
- Decima lo que sale del campo fino (el casco pasó de 6.700 a 2.100 caras).
- **Pelo en LOD hecho a mano:** lod0, lod1 y lod2, con menos tarjetas y más anchas
  (`tarjetas(..., ensancha=)`). La decimación automática destroza las tarjetas.
- Comprueba con `client/tests/yermon_inspecciona.gd`: huesos, mallas, duración y root motion de
  cada marcha. Las velocidades tienen que salir exactas.

### El atlas de pelo para el juego

- El atlas que se veía bien en Blender (hebras sueltas, alfa 0,2 a media tarjeta) **en el juego
  se queda en escamas cortas**. Blender lo salvaba promediando muchas muestras por píxel.
- Para el juego tiene que ser **denso**: opaco hasta el 70-80 % del largo y deshilachado solo en
  la punta. Se mide con PIL fila a fila.
- En Godot, **recorte de alfa** (0,45) con mipmaps. El png va suelto y no el que lleva dentro el
  glb: en su `.import`, `mipmaps/generate=true` y `compress/mode=2`.
- El alfa dither se ve como ruido sin TAA.
- `rim` en el material da pelusa en el contorno.
- El pelo **no proyecta sombra**: la del cuerpo basta para el suelo, y la del pelo medio era casi
  la mitad del coste de la manada.
- **Sin resolver (yermón, 27/10): de cerca el pelo se lee como escamas.** No es la sombra propia
  ni la raíz oscura del atlas (probadas las dos). Sospechas: el SSAO entre tarjetas y la piel
  oscura que asoma. El siguiente paso es un sombreador de pelo propio (sombreado por hebra,
  oclusión dentro de la tarjeta, sin SSAO) y más capas. De lejos y a media distancia se ve
  bien.

### Nodo de la criatura (`client/scripts/Yermon.gd`)

- Los bucles se marcan al cargar (`loop_mode`): el glTF no los trae.
- `root_motion_track = "<esqueleto>:raiz"`: el avance de la animación no mueve la malla y el nodo
  lo coloca quien gobierna. Las marchas ajustan el ritmo con la velocidad real
  (`VEL_MARCHA`), así que el pie no patina.
- Los materiales se rehacen en Godot (el glTF pierde los nodos de mezcla de Blender): piel con
  color de vértice, pelo con el atlas, cuernos con color. Hay una caché por tinte.
- LOD del pelo con `visibility_range`. Ojos, párpados y boca solo a menos de 90 m. De lejos se
  anima a saltos (`ritmo_lejos`).

### Manadas (`client/scripts/ManadasPlaneta.gd`)

- **Deterministas sin red:** celdas de 5 km sobre el cubo proyectado, y en cada celda manada sí o
  no por hash. Un lazo de paradas sobre suelo válido (sin agua, sin roca, sin cuesta, lejos de
  ciudades, pueblos, bases, ruinas y maravillas) y un horario con el reloj del servidor
  (`CaravanasPlaneta.ahora()`).
- Cada miembro tiene un hueco en la fila y un sitio de pasto, y se mezclan durante 18 s al
  arrancar y al llegar.
- La actividad en reposo (pastar, reposo, mirar, sacudirse) va por bloques de 22 s según un
  hash. En las paradas largas, algunos se echan: tumbarse, tumbado, levantarse, con `seek`
  para que todos los clientes vean lo mismo.
- **Lo único local es el susto:** con el jugador a menos de 32 m huyen; a menos de 75 m se
  alertan.
- El pelaje se tiñe según el clima de la querencia: nieve clara, arena en el desierto.
- Se crea en `ShipController` junto a las caravanas, menos en los mundos volcánicos.
  `SIN_MANADAS=1` lo apaga.
- Banco real: `NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=manadas_real VENTANA=1 FOTOS=<dir> node
  server/tests/carga_cliente_real.js`.

## Aves (el estelero, 27/10)

Archivos: `blender/estelero.py`, `estelero_rig.py`, `estelero_anim.py` y `estelero_animar.py` (más
`estelero_mirar.py` para fotografiar una pose desde varias vistas).

- **Plumas en tarjeta, no pelo:** la clase `Tiras` monta cualquier pluma como una tira (contorno,
  remera, cinta). Las del cuerpo van tendidas hacia atrás como tejas: de cerca se leen como
  escamas, que es lo que tiene que parecer una pluma. Cada pluma guarda su etiqueta en
  `ob["plumas"]` y el rig pesa por etiqueta. Cada pluma es **rígida**: todos sus vértices llevan
  los mismos pesos, menos las cintas, que se reparten por su cadena de muelles.
- **El ala** es un perfil NACA cargado sobre el borde de ataque más remeras sueltas, que hacen
  el borde aserrado y las puntas abiertas. Se pesa por la fracción de envergadura (húmero,
  antebrazo, mano y punta) y la raíz se queda en parte con el torso.
- **El pico** sale de un solo campo cortado por un plano de comisura (`c.d = max(c.d, corte)`):
  dos mitades cerradas que encajan. La cara del corte se pinta como interior de la boca. Las
  cadenas de conos dejaban bultos en las uniones.
- **Ejes de las alas:** anima en ejes locales (`local()`), los mismos del banco de poses. Con los
  ejes de mundo de `Pose.gira` cambia el orden de Euler y, con ángulos grandes, las primarias
  salían de canto.
- **Aleteo:** la bajada dura más que la subida; la mano llega con retraso (látigo); en la subida
  el ala se recoge y abre las primarias; el cuerpo sube con la bajada y el cuello lo compensa.
- **Árbitro de vuelo:** un ave no pisa, así que mide otras cosas: ala dentro del cuerpo (solo
  vértices que en reposo están fuera), alas cruzadas sobre el lomo y saltos de más de 20° entre
  fotogramas. Se excluyen los muelles y los párpados, porque un parpadeo es así de rápido.
- **Cuaterniones:** antes de grabar se igualan los signos (q y -q). Godot interpola los
  componentes y un cambio de signo da una vuelta entera.
- **Ala plegada del todo:** con un perfil continuo no se encoge. Para picados, medio plegada.
- **En Godot** (`Estelero.gd`, `EsteleroBandada.gd`): una criatura que acompaña a la nave no va
  por celdas como las manadas. Es un efecto local de la nave, como BandadasAves.
  - Mientras van a la par, cada ave se simula en un marco que sigue a la cabina (posición y
    velocidad relativas, muelle amortiguado hacia su hueco). En el mundo, el ruido de la velocidad
    de la nave las iba arrimando a la deriva. Ese marco es un **ancla suavizada**, no la cámara
    tal cual: ver el apartado siguiente.
  - Los huecos se colocan donde se ven: por el parabrisas, entre montantes y pantallas, y
    corregidos con el cabeceo de la cámara de cabina. Se mira con fotos reales, no con números.
  - La animación se elige con el empuje suavizado; si no, cada toque de acelerador la cambia.
  - En un banco sin ventana, el AnimationPlayer no avanza solo: hay que llamar a `advance(dt)`
    o las tomas sueltas no acaban nunca.

### Que no copien la turbulencia de la nave (27/10)

**El problema.** Si la posición de un ave se calcula como cámara + marco·hueco, el ave hereda cada sacudida de la cabina.

**La solución.** Medirlas contra un ancla suavizada (`EsteleroBandada._suaviza`):
- La velocidad sale de `velocidad_cabina()`, con un filtro.
- La diferencia lenta con el avance real se aprende con un integrador. `velocidad_cabina` va 10-15 m/s por debajo.
- La posición de la cabina corrige la velocidad del ancla, no su posición. Con un filtro de primer orden sobre la posición pasaban 100 m/s² de tirones.
- La orientación pasa por dos filtros seguidos.
- En un fotograma de más de 75 ms, el ancla se mueve en bloque con la cabina.

**Cómo medirlo.**
- Temblor = cuánto se aparta la aceleración de cada fotograma de su media del último cuarto de segundo.
- Emparejar cada muestra con el paso de tiempo del fotograma anterior: `process_frame` llega antes de que se muevan los nodos.
- Grabar los vídeos en memoria y escribirlos al final.
- No sirve sacar la velocidad de lo que avanza la cámara: va a tirones de 35-75 m/s, y adelantar
  el ancla con la aceleración que sale de ahí la mandaba 20 m por delante.
- El bucle del ancla va amortiguado al 0,77 (`SUAVE_POS` 1,2, `SUAVE_CORR` 3, `APRENDE` 0,3).
  Con menos amortiguación se pasea 10 m por delante y por detrás de la cabina.
- En el banco sin ventana, mete temblor a propósito en la nave falsa (bote, cámara, morro) y una
  `velocidad_cabina` que mienta un 15 %.
- Resultado en el juego real: 2-4 m/s² de temblor en las aves, contra 400-800 en la cámara.

## Bichos sin patas que nadan en arena (el cavador de dunas, 27/10)

Archivo: `blender/cavador.py` (`-- fotos asoma solo=a,b`). Fotos en `_fotos_cavador/`.

- **Cuerpo blando + piezas duras aparte.** El cuerpo sale del mismo campo que el yermón
  (`yermon_sdf.Campo`): un elipsoide por segmento con unión suave, y la cintura entre segmentos sale
  sola. Las placas del lomo, la pala de la cabeza, las aletas, el timón y los snorkels van como
  piezas propias: cada placa será rígida a su hueso de segmento.
- **Placas paramétricas, no SDF:** una concha elíptica por segmento (`placa(k)`), con capa exterior
  e interior cosidas por los bordes. Delante se mete bajo la anterior y detrás se abre (r·1,06 →
  r·1,15). Las tejas solapan **de delante hacia atrás**, y la pala de la cabeza monta encima de la
  primera placa. La quilla acaba en un diente que vuela sobre la placa siguiente.
- **Eje del cuerpo como función de s** (0 = punta de la pala, 1 = punta de la cola): `radio(s)`,
  `y_de(s)` y `z_eje(s)`. El vientre apoya en el suelo, así que el eje sube y baja con el radio.
  Todo lo demás (placas, peines, aletas, colores) se coloca con esas tres funciones.
- **La pala (escudo de la cabeza) en concha paramétrica**: el ancho en planta (`_pala_ancho`) y la
  altura de la línea media (`_pala_z`) van por separado, y luego se le suman la caída lateral, la
  cresta y las cejas. Con elipsoides del SDF parecía un platillo flotando. **Ojo:** el hocico del
  cuerpo atravesaba la pala por debajo (manchas oscuras en la foto); hay que mirar siempre la
  cabeza de cerca y desde abajo.
- **Fotos de cómo asoma sin rig:** `curvar(obs, puntos)` lleva el eje recto por un camino
  Catmull-Rom. Cada vértice conserva su desplazamiento respecto al eje en el marco local
  (delante, arriba, lado = delante × arriba). La tangente se saca con `np.gradient` del camino
  muestreado: restar dos puntos interpolados daba cero más allá del final. `dunas()` levanta
  cordones a los lados por donde el cuerpo pasa cerca de la superficie, un surco que se borra con
  la distancia y un cráter donde sale. El polvo es un volumen en elipsoides con ruido, más granos
  sueltos de 6-18 mm (los de 3-4 cm parecían piedras).
- **Contraste con la arena:** con el ocre del mismo valor que la arena desaparece (bien para el
  juego, mal para revisar). Placas tostadas oscuras, borde trasero casi negro y quilla clara.

### Rig de un cuerpo segmentado (`blender/cavador_rig.py`, 27/10)

- **Columna que nace en el medio, como en una serpiente.** El tronco tiene un hueso por segmento.
  La cadena arranca en `seg_06`, el centro de masas, y de ahí sale una rama hacia la cabeza
  (huesos que apuntan a +Y) y otra hacia la cola (apuntan a -Y). Si la raíz de la cadena fuera la
  cabeza, girarla arrastraría todo el cuerpo.
- **Sin controles ni IK:** la fase 3 colocará cada segmento siguiendo un camino.
- **Signos:** con la Z local arriba en todos, la X positiva sube la punta en las dos ramas. El giro
  lateral sale con signo contrario en la rama de atrás: `doblar(rig, hueso, arriba, izquierda, giro)`
  lo corrige. Con eso, `izquierda` es la curvatura del cuerpo y vale lo mismo en toda su
  longitud, así que una onda es `sin(i)` sin más.
- **Pesos sin `ARMATURE_AUTO`:** en un tubo es mejor pesar con la coordenada s del eje
  (`pesos_eje`). Cada tramo es rígido en su centro y se funde con el vecino solo cerca de la junta
  (±32 % del tramo más corto). Las piezas duras van rígidas a su hueso: placa → `seg_k`, y pala,
  ojos, flecos y cavidad de la boca → `cabeza`. Cada lámina de los peines toma entera los pesos de
  la piel en su raíz. Las aletas se funden con su segmento en el muñón.
- **`vertex_groups.add` agrupado por valor:** en los tramos rígidos casi todos los pesos valen 1,
  así que se hace una llamada por valor y no una por vértice.
- **La cabeza manda en todo lo que tapa la pala:** si la piel bajo el escudo se pesa a un hueso
  de cuello, al doblarlo la pala rígida se separa de la cara. La cabeza va de la junta 0 a la punta.
- **La boca otra vez como pieza propia:** pesar el labio sobre la piel de 5 cm solo hacía una
  muesca, igual que en el yermón. Se vacía su sitio en el campo del cuerpo y el labio de abajo es
  un campo fino aparte. Al abrir aparecen la cavidad y la criba de flecos.
- **Banco:** `-- poses` saca `pose_*` (entero) y `piel_*` (sin placas ni pala, que tapan los
  defectos), más `parpadeo_0/50/100`. El ojo vive bajo el ala de la pala, así que en esas tres
  fotos se oculta la pala: con ella, la cámara solo veía el borde del escudo.
- En las poses de prueba, los extremos del cuerpo atraviesan el suelo (lomo arqueado,
  zambullida). Es lo esperado en un banco sin corrección: el árbitro de la fase 3 tendrá que
  medirlo, y solo se permite donde el bicho entra en la arena.

### Animar un cuerpo sin patas (`cavador_anim.py` + `cavador_animar.py`, 27/10)

```bash
E:/BLENDER/blender.exe -b blender/cavador.blend --python blender/cavador_animar.py -- [solo=a,b] [hojas] [videos]
```

- **Motor de camino (`Esqueleto.sobre`):** en cada instante hay una polilínea de delante hacia
  atrás (`Camino`, con su largo acumulado y un «arriba» transportado desde atrás para que no gire
  de más). Cada hueso del eje se coloca por sus coordenadas de cuerpo (u desde la punta de la
  pala, h altura), como un tren en su vía. `locales()` pasa las matrices a giros locales recorriendo
  la jerarquía: `L = (R_padre⁻¹·R)⁻¹ · M_padre⁻¹ · M`. En los huesos conectados se descarta la
  traslación.
- **Dos maneras de mover:**
  - **En el sitio** (`forma`: nadar, acechar). La forma cambia con una onda que viaja de la cabeza
    a la cola, `sin(2π(u/λ − t/T))`; con `+t/T` iría al revés. El cuerpo se ancla por el segmento
    central para que la cola no encoja hacia delante cuando ondula. No lleva root motion.
  - **Camino quieto y cuerpo que desliza** (reptar, salir, zambullirse). Cada punto pasa por donde
    pasó la cabeza, así que no patina por construcción. La raíz lleva lo que avanza la cabeza en
    Y (root motion), y en un ciclo de reptar el cuerpo desliza justo un periodo del camino.
- **Bajo la arena, lo que sigue el camino es el EJE, no el vientre** (`EJE_H` fijo). Si cada punto
  guarda su altura de reposo, el tubo cambia de altura al deslizar y el agujero se paseaba 0,57 m.
  Sobre el suelo (reptar), en cambio, va por el vientre para que apoye entero.
- **Capas encima del camino:** `doblar(M, hueso, arriba, izquierda, giro)` gira un hueso y
  arrastra todo lo que cuelga hacia su punta (mirar con el cuello). Aletas, snorkels, boca,
  párpados y timón van con giros locales. Los snorkels y el timón son muelles de `Toma`.
- **La brecha** es un único camino quieto: recto enterrado, sube por un agujero, arco y baja por
  otro agujero. Salir, alzado, golpe, respingo y zambullirse son el mismo camino con el cuerpo en
  otro sitio (`A0`, `A_ALZADO`, `A_DENTRO`). El golpe y el respingo deforman el arco solo pasado el
  agujero (`brecha(golpe=g)`; con g negativo se recoge hacia atrás), así el agujero no se mueve.
  Todo enlaza: las capas de mirar valen 0 en t=0.
- **Árbitro de un cuerpo sin patas** (sustituye al de pies y al de alas):
  - **Suelo por acción:**
    - *enterrado*: el eje no sale de la arena.
    - *superficie*: la piel y las aletas, no más de 5 cm bajo z=0.
    - *brecha*: el eje cruza z=0 solo junto a los agujeros declarados, y la nube de cruces de
      cada agujero no se extiende más de 0,3 m (es el «pie que no patina»).
  - **Codo:** máximo 24° entre segmentos. **El cuello** tiene su tope propio, 35°: la cabeza es
    rígida y mide 0,94 m, casi tres segmentos, así que la misma curva le da casi el triple de
    ángulo. Bajarlo a 24° pedía un arco de más de 1,5 m de radio.
  - **Cuerpo cruzado:** dos juntas a 5 o más de distancia no se acercan más que sus grosores.
  - **Saltos:** máximo 20° por fotograma, también al cerrar el ciclo.
- **Lo que encontró el árbitro:** el agujero que se movía (eje frente a vientre), el cuello a 50°
  (un arco demasiado cerrado justo donde está la cabeza más un cabeceo extra encima), y un respingo
  con saltos de 32° al extrapolar un golpe más largo.
- **Revisión:** en las acciones enterradas se saca también una versión «rayos X» sin arena
  (`*_rayos`); si no, solo se ven los dientes de la quilla. La arena del render lleva un cerco
  alrededor de cada agujero.

### El cavador en Godot (27/10)

Archivos:
- `blender/cavador_exportar.py` → `client/assets/fauna/cavador/cavador.glb`
- `client/scripts/Cavador.gd` (el bicho)
- `client/scripts/CavadoresPlaneta.gd` (grupos y comportamiento)
- Bancos: `client/tests/cavador_inspecciona.gd`, `cavador_logica.gd` (sin ventana) y `cavador_real.gd`.

**Exportar e importar**
- **`raiz` y `centro` no deformaban:** con `export_def_bones=True` no salían, y sin ellos no hay root
  motion. La exportación les pone `use_deform=True` antes de exportar.
- **El nodo va a ras de la arena.** Las animaciones ya llevan la hondura (z=0 es la superficie), así
  que el juego no tiene que hundir nada.
- **Root motion aplicado a mano:** `Cavador.avance()` devuelve `global_basis * ap.get_root_motion_position()`
  y el grupo lo pasa a su marco. En el banco se midió 4,87 m al salir y 10,73 m al zambullirse,
  frente a los 4,90 y 10,79 de Blender.
- **Agujeros y punto de golpe salen de Blender** (`cavador_anim.agujeros()` y la cabeza en el arco),
  en el marco del nodo al empezar la toma; en glTF delante es -Z. El primer punto de golpe estaba
  0,5 m alto y 1,8 m corto: se vio con una traza (`TRAZA_CAVADORES=1`) y no probando constantes.
- **`class_name` recién creado no existe** para un `--script` hasta que el editor rescanee. Se
  usa el `preload` (`CAVADOR.VER`) y, en el banco, `has_method` en vez de `is Cavador`.
- **`CPUParticles3D` no tiene `amount_ratio`** (es de `GPUParticles3D`). Además, el error de script
  en cada fotograma volvía el banco de 2 s en más de 5 minutos.
- **El polvo del agujero va con `top_level=true`**: el nodo avanza con el root motion y el agujero
  no puede ir con él.

**El banco sin ventana**
- **El temblor falso tiene que oscilar alrededor del sitio, no sumarse:** sumado, el speeder falso
  se iba 7 m de paseo y la pala fallaba por eso, no por el cavador.
- Se pasa con varias semillas (`SEMILLA=1..6`): el primer golpe da siempre, a 1,6–1,9 m.
- **Nadando a 7 m/s por las dunas** hay que medir el suelo cada 0,05 s; cada 0,12 s se separaba
  0,64 m de la arena.
- Los errores de `NetworkManager` en el banco sin ventana son de los autoloads que no se cargan y
  no afectan.

**Enganches en el juego**
- Todos los disparos pasan por `ArmaMano.rayo` (los propios, los de otros jugadores y los de los
  guardias): ahí se avisa con `call_group("cavadores_planeta", "tiro", a, b)`.
- El speeder tiene `golpe_externo(impulso, aturdir)`: suma velocidad y reutiliza el `_aturdido`
  de las carreras.

**Nidos de yacimiento y radar (27/10)**
- **Los cristales que se recogen son del servidor** (afloramientos de `server/prospeccion.js`, en
  `get_deposits_for_planet`), y el servidor no sabe dónde caen los nidos al azar: le falta la
  clasificación de biomas del cliente. Por eso los nidos que guardan cristales se ponen sobre los
  yacimientos (`grupo_de_yacimiento`): cada guardián se entierra a 5–9 m de un cristal que caiga en
  arena, como mucho 5 por yacimiento. No hace falta tocar el servidor y en multijugador cuadra
  solo. Los nidos al azar siguen, pero sin cristales.
- El grupo de un yacimiento **se calcula una vez**: si alguien recoge un cristal, su guardián sigue
  en su sitio.
- **Un yacimiento abarca hasta 1,5 km:** el susto de un tiro solo contagia a los del grupo que
  están a menos de 150 m (`CONTAGIO`), no a todos.
- **Radar:** `Cavador.estado` y `Cavador.guarda` los pone el grupo; `PantallaSpeeder._datos` los
  recoge del grupo `cavador`. El lienzo pinta una ola roja, con aro ámbar si guarda cristales,
  late si viene a por algo y avisa con «⚠ CAVADOR A n m». Entra en `TIPOS_RADAR`, así que la
  ventisca también lo ciega.
- En el banco real, el radar se comprueba pintando `PantallaSpeederLienzo` en un SubViewport con
  los mismos datos, sin speeder de verdad.

## Una bestia que anda sobre los nudillos (el tolmo, 27/10)

Archivos: `blender/tolmo.py` (modelo, `-- fotos`, `rig`, `poses`, `solo=a,b`) y `blender/tolmo_rig.py`.
Se ejecuta también **por el MCP en el Blender abierto**: `exec(open(ruta).read(), {"__file__": ruta,
"TOLMO_ARGS": ["poses"]})`, unos 40 s con 8 poses. Una tanda de más de ~10 fotos se acerca al límite del MCP.

- **Reutiliza el rig del yermón:** con los mismos nombres de hueso en las patas (humero, antebrazo,
  mano, muslo, tibia, pie, ctrl_mano, ctrl_pie, polo_codo, polo_rodilla), `yermon_rig._restricciones`
  y el ajuste de polos valen tal cual, y también los pesos en numpy (`suavizar_pesos`, `limitar_pesos`, `_baricentricas`).
- **Costra rígida por laja:** igual que las tarjetas de pelo. Cada laja lleva en una capa de cara su
  número y todos sus vértices toman los pesos de la piel en su centro.
- **Membrana al alzar el brazo:** el pesado automático da al húmero parte del costado y del pecho. Hubo que:
  - quitar al húmero lo que queda dentro del tronco, salvo el deltoides (a menos de 1,3 m del hombro), y pasarlo a la columna;
  - y, sobre todo, no alzar el brazo 150° a pelo: la escápula tiene que subir y echarse atrás con él. La carga del lanzamiento va con el brazo atrás a la altura del hombro, no por encima de la cabeza.
- **Revisa qué pesa cada hueso antes de tocar más constantes:** la membrana que quedaba venía de unos
  140 vértices de la garganta y el lado del cuello (y = 2,3) con un 50-60 % de peso del húmero. La
  máscara de corrección los dejaba fuera.
- **Hueso auxiliar de axila** (`axila.X`, que copia en LOCAL la mitad del giro del húmero): no
  sirve llenarlo solo con lo que se quita al húmero (se quedaba con 26 vértices). Se pesa por zona,
  tomando una parte del tronco y otra del brazo.
- **Con un deltoides enorme y piel lineal (la de Godot), abrir el brazo por encima del hombro siempre
  estira hasta el cuello.** Es mejor elegir el gesto: el lanzamiento de lado (extensión del
  hombro, la piedra atrás y abajo) deja la piel limpia. El de por encima del hombro se queda como
  `lanzar_alto`. Para torcer el tronco sin pensar en ejes locales: `girar_mundo(rig, hueso, 'Z', grados)`.
- **Antes de tocar pesos, mide:** `blender/tolmo_estiron.py` (`medir(pose, zona)`) compara el largo
  de cada arista entre una pose y el reposo, y dice qué huesos pesan donde peor sale. Con él
  salieron estos tres fallos:
  - **El pecho pesaba en el cuello y la cabeza:** en una bestia encorvada, la columna corre por la
    espalda y el pecho queda más cerca de los huesos del cuello. Al girar la cabeza, tiraba del pecho.
  - **La garganta pesaba en la cabeza:** la piel bajo la mandíbula se aplastaba hasta el 18 % y
    hacía un surco oscuro.
  - **Los cortes duros de las correcciones** («hasta y = 2,7») dejaban rayas. Todas las máscaras
    tienen que tener rampa.
- **Si el brazo está fundido con el costado en el modelo, ningún peso lo arregla.** Con uniones suaves
  (k 0,4) el campo pega antebrazo y codo al flanco, y al mover el brazo esa piel se estira metros.
  La solución fue del modelo: codos 30 cm más afuera y uniones duras (k 0,18-0,25) en el brazo.
- **Un tope al peso del húmero por la distancia a su eje** (1 dentro de su grosor y 0 a 1,35 m),
  aplicado después de suavizar: el suavizado volvía a meter peso del brazo en el pecho.
- **Lo que los pesos no arreglan, una forma correctora** (`tolmo_rig.correctora`). En la pose se
  relaja la piel de una zona: se igualan los largos de arista al reposo y se mueve solo por la
  superficie (se quita la componente normal). La corrección se suaviza un poco y se pasa al espacio
  de reposo con la inversa de la matriz de piel de cada vértice (`M⁻¹·delta`). Queda como forma de la
  malla `corr_<pose>`, que la pose enciende y `descanso` apaga.
  - En el lanzamiento, el peor estirón del pecho bajó de 6,6 a ~4, y las vetas desaparecieron.
  - Suavizar mucho la corrección la diluye: 3 pasadas al 30 % y 160 de relajación.
  - En Godot hay que animar el peso de la forma junto con la pose (el glTF exporta las formas de la malla y su animación).
- **Hombro doblado como una manguera:** mide el giro del húmero respecto a la escápula
  (`tolmo_rig.giro_hombro`). Con el polo del codo puesto a ojo daba 154°, casi todo torsión del
  brazo sobre su eje, y la piel lineal aplasta el hombro como un caramelo envuelto.
  - `elegir_polo(rig, lado)` prueba el polo alrededor del eje hombro-muñeca y deja el que menos
    retuerce: 83°, y el hombro vuelve a tener forma. Úsalo en cada pose y en cada fotograma que mueva
    mucho un brazo.
  - Que la escápula acompañe al brazo (retraída con él) y que el deltoides entero pese en el húmero:
    repartido entre escápula y húmero, media bola se queda y la otra media se va.
  - La correctora con coordenadas laplacianas (la curvatura de reposo girada con la piel) devuelve el
    bulto; igualar solo los largos de arista no lo hace.
- **Cuenta las caras volteadas** (`tolmo_estiron.volteadas`: la normal de la cara contra la de sus
  vértices). En el tolmo hay unas 15 bajo la mandíbula en las poses que bajan la cabeza.
- **Pesos geométricos «iguales a la rampa» en la franja brazo-tronco: no.** La franja deja fuera los
  vértices que llevan peso del muslo y aparecen saltos nuevos en su borde.
- **El calor también confunde brazo y muslo** cuando están pegados: la corrección del brazo se limita a y > 0,45 (delante de la rodilla).
- **Párpados de casquete en un ojo que mira adelante:** giran en X (el eje lateral del hueso). Ojo al
  signo: el superior se abre con +X y cierra con −X, el inferior al revés. Con los signos cambiados, en
  reposo el párpado tapa el ojo y «cerrar» lo abre.
- **Dientes que asoman por la comisura:** se resta una ranura fina en el campo del labio y cada diente se
  pega a la piel con `closest_point_on_mesh`. Si se ponen a ojo, cualquier retoque del morro los entierra.

### Animar al tolmo (`tolmo_anim.py` + `tolmo_animar.py`, 28/10)

```bash
E:/BLENDER/blender.exe -b blender/tolmo.blend --python blender/tolmo_animar.py -- [solo=andar,lanzar] [hojas] [videos]
```

Crear las 12 acciones tarda unos 10 s; las hojas, 2 minutos.

- **Marchas** (andar, carga, girar) con el motor de pasos del yermón adaptado a los nudillos:
  - la mano rueda sobre los nudillos al despegar (−28°) y el pie sobre los dedos;
  - la suela de cada mano y cada pie se mide en la malla de reposo (`preparar`);
  - los hombros se mecen con las manos («meneo»).
- **El resto, con poses clave cacheadas** (`clave()`: cada una se calcula una vez) y mezcla por
  hueso (slerp y lerp, más la correctora en línea).
  - Cada tramo tiene su curva: `suave`, `arranca<e>` o `frena<e>`.
  - Para que dos tramos enlacen a la misma velocidad, e·Δ/duración tiene que ser igual a los dos lados.
  - Un lanzamiento necesita una clave intermedia, con el brazo a media vuelta: sin ella, el brazo
    va por el camino corto y el codo cambia de lado (80° en un fotograma).
- **El grabador lee `matrix_basis`**, porque las poses mezclan giros locales, giros en ejes de mundo y la IK.
- **Trampas que costaron una pasada cada una:**
  - `girar_mundo` sin `view_layer.update()` antes lee la pose del fotograma anterior: el giro se acumula (107° de cadera a los 100 fotogramas).
  - Con la acción anterior asignada al rig, cada actualización la vuelve a aplicar encima (el reposo arrastraba los 3,4 m de raíz de andar). Hay que soltarla antes de grabar.
  - `yermon_rig.descanso` deja los huesos en Euler, y Blender ignora las curvas en cuaterniones al reproducir. Pon todo en cuaterniones antes del árbitro y de guardar.
  - Los muelles se simulan en el espacio de la armadura. Con el avance de la raíz, el saco se quedaba atrás todo el paso y saltaba de un tope al otro al cerrar el ciclo. Se simulan sin la raíz.
  - Ángulo entre cuaterniones: `min(a, 360 − a)`, porque q y −q son el mismo giro.
  - Blender 5: para animar una forma de la malla en la misma acción, se asigna la acción a la `Key`
    **antes** de `fcurve_ensure_for_datablock`.
- **El árbitro** mide alcance, suelo (con el fotograma y el punto), saltos de más de 20° y el giro
  del hombro. En las acciones tumbadas no mide el alcance, porque un brazo suelto que no llega no
  patina.
- **Tumbado:** después de volcar el centro, los controles se ponen en el mundo (con `p.matrix`). Si
  no, vuelcan con el cuerpo y quedan con los brazos en el aire.
- Las acciones guardan `suelta` (fotograma en que suelta la piedra), `golpe`, `mano` y `velocidad`.

### El tolmo en su cueva (Godot, 28/10)

Una criatura que vive en un sitio montado por piezas (`CuevasPlaneta.gd`) y no en manadas sueltas:

- **El estado es del servidor** (`server/tolmo_ia.js`, compartido por todos). El cliente solo pone la
  animación que le dicen desde su segundo (`pon_estado`: `anim` y `t`) y enciende la correctora del
  pecho al cargar el lanzamiento.
- **Un gestor por planeta:** cuidado con las `static var` que escriben todos cada fotograma (la luz
  bajo techo). Tiene que mandar uno solo, el que tiene la cámara dentro.
- **Bancos:** `cueva_logica.gd` y `cueva_huecos.gd` sin ventana. El real es `CUEVA=1 SCRIPT=cueva_real`
  con `AJUSTES` para debilitarlo. En el real, no pongas cámaras justo en la junta de dos piezas ni
  dentro del atrezo, porque la foto engaña.

## Trampas de este entorno

- **Bash y heredocs largos con comillas:** a veces fallan con un "unexpected EOF". Escribe el
  código con Write en un archivo propio, o con un parche Python de reemplazos exactos (con
  `assert s.count(a) == 1`).
- **Parches con tildes:** si el texto que se busca lleva "Á" o un `\n` dentro de una cadena, el
  reemplazo puede no casar. En esos casos, Edit.
