---
name: pueblos-bioma
description: Crea pueblos procedurales (kit de piezas en Blender + generador por semilla en el servidor + montaje en el cliente) que sustituyen a los puestos de carga de un bioma de planeta (nieve, volcán, selva, templado...), igual que se hizo en el desierto. Úsala cuando el usuario pida pueblos, asentamientos o puestos de contratos generados para un bioma nuevo, cuando traiga láminas de referencia de un pueblo para otro tipo de planeta, o al tocar server/pueblos.js, tools/blender_pueblo_kit.py o client/scripts/PuebloDesierto.gd.
argument-hint: "<bioma> (y pegar las imágenes de referencia)"
---

# Pueblos procedurales por bioma

El argumento es el bioma (p. ej. `nieve`). El usuario suele pegar imágenes de referencia en el
mismo mensaje: son la guía visual. **Responde siempre en español.**

## Antes de nada

1. Lee entera la guía `docs/guia_pueblos_por_bioma.md`: pasos, archivos, comandos y **todos los
   problemas ya resueltos** (fps, colores, bisel, mercado vacío, tierra pisada, heredocs de bash,
   reimportar los GLB…). No los vuelvas a descubrir.
2. Lee las memorias `pueblos-desierto.md`, `casa-terreno-allanado.md`, `bases-desierto.md`,
   `blender-mcp.md` e `imagenes-en-movil.md`.
3. Comprueba que Blender está abierto (puerto 9876); si no, lánzalo (ver `blender-mcp.md`).

## Reglas

- **Pregunta primero** con `AskUserQuestion` lo que dice la guía (planetas, tipos, vida, interiores,
  terreno). **Animales: no**, salvo que el usuario diga lo contrario para ese bioma.
- **Generaliza, no copies.** El sistema del desierto ya existe: añade un estilo (`estiloDe(planeta)`,
  `p.estilo`, una tabla `ESTILOS` en `server/pueblos.js` y el kit y los materiales por estilo en el
  cliente). El desierto tiene que seguir funcionando igual.
- **El kit va en un script propio** (`tools/blender_pueblo_<bioma>_kit.py`, con prefijo propio) que
  reutiliza `G`, `objeto_blando`, `_une_materiales` y `masa()` del kit del desierto. Todo con
  **color de vértice y un solo material** desde el principio.
- **Mucho detalle en los modelos** (lo pide el usuario): revisa cada grupo de piezas en un render de
  Blender antes de seguir, y compáralo con las láminas.
- Mantén el **mismo número de ranuras y bahías** por tipo, y `Puestos.modelo(puesto)` con el puesto.
- **Manda capturas con `SendUserFile`** en cada hito: kit, pueblo en Blender, pueblo en el juego.
- **Mide los fps** con el banco real (con y sin pueblo, con y sin vida). El objetivo es 55-60 fps.

## Hecho cuando

- Los tests pasan: `node server/tests/puestos.js`, `contratos.js` y `cajas_en_juego.js` (también la
  variante del pueblo).
- El banco real da fotos buenas y fps de 55-60.
- La guía y la memoria están al día con lo nuevo que hayas aprendido. **Si encuentras un problema que
  no estaba en la guía, añádelo a la sección 4 de `docs/guia_pueblos_por_bioma.md`.**
