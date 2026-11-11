---
name: criaturas-animadas
description: Crea criaturas animadas para el juego (animales de manada, aves y otros voladores, fauna que acompaña a la nave, monturas, bestias) desde imágenes de referencia hasta Godot, igual que se hizo con el yermón y el estelero. El modelo sale de un campo de distancias con pelo o plumas en tarjetas, el rig tiene IK de patas o alas pesadas por envergadura, mandíbula o pico, párpados y huesos de muelle, y las animaciones son procedurales (motor de pasos o aleteo, poses clave, muelles simulados) y pasan por un árbitro (patinaje y suelo, o alas dentro del cuerpo y saltos). En Godot se comprueba con bancos sin ventana y en el juego real con fotos y vídeo. Úsala cuando el usuario pida un animal, un ave, una criatura o una montura nueva, traiga capturas de un bicho para recrearlo, pida rigging o animaciones "de calidad" para una criatura, o al tocar blender/yermon*.py, blender/estelero*.py o los scripts de fauna del cliente (Yermon.gd, ManadasPlaneta.gd, Estelero.gd, EsteleroBandada.gd).
argument-hint: "<criatura> (y pegar las imágenes de referencia)"
---

# Criaturas animadas

El argumento describe la criatura. El usuario suele pegar capturas de referencia. **Responde
siempre en español** y manda imágenes y vídeos con `SendUserFile` (sigue el trabajo desde el móvil).

## Antes de nada

1. Lee entera `docs/guia_criaturas.md`: el flujo, los comandos y **todos los problemas ya
   resueltos**, con terrestres y con aves. No los vuelvas a descubrir.
   - Terrestres: metabolas, voxel remesh, burbujas del SDF, pelo que se mete en el cuerpo, atlas volteado, colores en lineal, patas sin juego, boca, párpados, pesos sin interfaz, acciones de Blender 5.
   - Aves: plumas por etiqueta, pico cortado por la comisura, ejes locales del ala, signos de los cuaterniones, árbitro de vuelo.
   - Godot: LOD, huecos vistos desde la cabina, turbulencia de la nave, cómo medir en el juego.
2. Lee las memorias `sin-nombres-de-franquicias.md`, `blender-mcp.md` e `imagenes-en-movil.md`,
   y la de la criatura más parecida: `yermon.md` (camina) o `estelero.md` (vuela).
3. Elige la plantilla por cómo se mueve y **copia y adapta**:
   - **Camina** (manada, montura): `blender/yermon.py`, `yermon_rig.py`, `yermon_acciones.py`, y en el cliente `Yermon.gd` y `ManadasPlaneta.gd`.
   - **Vuela**: `blender/estelero.py`, `estelero_rig.py`, `estelero_anim.py`, `estelero_animar.py` y `estelero_exportar.py`, y en el cliente `Estelero.gd` y `EsteleroBandada.gd`.

   Reutiliza los módulos genéricos: `yermon_sdf.py`, el pelo, el motor de pasos, la `Toma` con muelles y el árbitro de `yermon_anim.py`, y los ayudantes de pesos de `yermon_rig.py`. Si algo se vuelve común a varias criaturas, sácalo a un módulo compartido en lugar de duplicarlo.

## Reglas

- **Diseño propio:** si la referencia es de una franquicia, se cambia lo que la delata y se le
  pone un nombre propio. Cada rasgo se justifica por el entorno donde vive.
- **Pregunta primero** con `AskUserQuestion`:
  - dónde vive (planetas, clima) y si va en manadas o bandadas, y de cuántos;
  - su tamaño (para un ave, la envergadura);
  - si camina: si es montable;
  - si vuela o acompaña a la nave: hasta qué velocidad aguanta.
- **Una fase cada vez, con visto bueno:**
  1. Diseño: fotos de frente, lado, tres cuartos y cabeza; para un ave, también desde arriba y desde abajo con las alas abiertas.
  2. Rig: banco de poses con pelo o plumas y sin ellos, y el parpadeo.
  3. Animaciones: vídeos y hojas de 8 fotogramas.
  4. Godot.

  No pases de fase sin que el usuario apruebe.
- **Todo por script que se pueda volver a ejecutar.** Nada a mano en Blender, que se perdería al
  regenerar. Cada script, con `-- fotos`, `-- poses`, `-- solo=` o `videos`, para repetir solo una parte.
- **Pasa el árbitro siempre.** No mandes animaciones con avisos: pie que no llega, suela o piel
  bajo el suelo, ala dentro del cuerpo, alas cruzadas o saltos de más de 20° por fotograma.
  Antes de mandarlas, revisa las hojas de 8 fotogramas.
- **Sé honesto sobre "AAA":** el resultado es sólido y medido, pero el último pulido sale de lo
  que el usuario vea en el juego. Díselo, y di también los límites que queden.
- Al terminar, actualiza la guía con lo nuevo que hayas aprendido y la memoria de la criatura.

## Fase 4 (Godot): cómo darla por buena

- **Dos bancos**:
  - Uno de lógica sin ventana (`client/tests/<criatura>_logica.gd`), con una nave o un planeta falsos, que compruebe las reglas: cuándo sale, dónde se pone, cuándo se va.
  - Otro en el juego real con `node server/tests/carga_cliente_real.js` (`SCRIPT=`, `VENTANA=1`, `FOTOS=`), que saque fotos, un vídeo corto y los fps con y sin la criatura.
- **Si se ve desde la cabina, compruébalo con fotos desde la cabina.** Los números no bastan:
  montantes, pantallas y el cabeceo de la cámara tapan lo que en las cuentas "está delante".
- **Mete en el banco de lógica lo que el juego hace mal**, a propósito:
  - temblor de la nave (bote, cámara, morro);
  - velocidades que no cuadran con lo que avanza la nave en el mundo;
  - lecturas sueltas fuera de rango.

  La nave real tiene turbulencia y avanza a tirones, y algo que vaya pegado a la cabina copia cada sacudida. El usuario lo nota enseguida en el vídeo.
- **Mide en el juego real con cuidado**:
  - `process_frame` llega antes de que se muevan los nodos: empareja cada muestra con el paso del fotograma anterior.
  - El temblor se mide como cuánto se aparta la aceleración de su media del último cuarto de segundo; así no cuentan los cambios de velocidad de verdad.
  - Graba el vídeo en memoria y escríbelo al final: guardar un PNG en cada fotograma congela el juego y falsea lo que se ve.
- **Cuando algo falle, traza antes de tocar.** Saca los números fotograma a fotograma (posición, velocidad, distancia a la cámara) y busca la causa. Probar constantes a ciegas costó varias pasadas de 4 minutos.
- En un banco sin ventana, el AnimationPlayer no avanza solo: llama a `advance(dt)`.
- Interruptores: `SIN_<CRIATURA>=1` la apaga; otro (como `ESTELERO_YA=1`) la saca enseguida para los bancos.
