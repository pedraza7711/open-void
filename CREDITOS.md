# Créditos de Open Void

**Open Void** — creado por Christian Pedraza, con la ayuda de Claude (Anthropic) como asistente de programación.

Todo lo que se ve y se oye en el juego sale de los scripts del propio proyecto: planetas, nubes, agua, ciudades,
pueblos, interiores, naves, fauna, árboles, trastos de azotea, sonidos y música. Este archivo reconoce el trabajo
ajeno del que se sirve. **Cualquier versión derivada tiene que conservarlo.**

## Motor y herramientas

- **Godot Engine** (MIT) — Juan Linietsky, Ariel Manzur y colaboradores. https://godotengine.org
  El juego usa una compilación propia en doble precisión.
- **Blender** (GPL) — Blender Foundation. Los modelos se generan con scripts de Python en Blender.
- **Node.js** y la librería **ws** (MIT) para el servidor.
- **FFmpeg** (LGPL/GPL) para codificar el audio sintetizado.

## Material de terceros incluido o del que se derivan assets

- **Fuentes Exo 2** (SIL OFL 1.1) — The Exo 2 Project Authors. Licencia en `client/assets/fuentes/OFL_Exo2.txt`.
- **Fuentes Rajdhani** (SIL OFL 1.1) — Indian Type Foundry. Licencia en `client/assets/fuentes/OFL_Rajdhani.txt`.
- **MakeHuman** (assets CC0) — base del cuerpo de los personajes. http://www.makehumancommunity.org
- **CMU Graphics Lab Motion Capture Database** — 15 de las 33 animaciones de los personajes parten de sus capturas.
  «The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from
  NSF EIA-0196217.»
- **RockForm** (GPL-2.0 o posterior) — Brian Y. Las rocas y asteroides se generan con sus nodos de Blender.
- **F5-TTS** (código MIT; pesos CC BY-NC 4.0) — Yushen Chen y colaboradores (SWivid), y el modelo afinado
  **F5-Spanish** de jpgallegoar. Generan las voces (IA de la nave, torre, radio, locutor y viajeros), que por eso
  van con CC BY-NC 4.0.
- **ElevenLabs** (plan gratuito) — la música y los sonidos de nave, puertas, armas y los lechos de ambiente por
  bioma. No tienen licencia libre: ver la excepción en [LICENCIAS.md](LICENCIAS.md).
- **Stable Audio Open 1.0** (Stability AI Community License) — **Powered by Stability AI.** Con este modelo se
  generaron los sonidos de pasos, caídas, posados, viento, costa, fauna suelta, latido y respiración de
  `client/assets/sonido/biomas/` (los que antes faltaban). https://stability.ai

## Ideas y fórmulas (sin código ni assets copiados)

- **Physical Atmosphere 2** (Physical Addons; Python GPL-3.0) — el modelo de dispersión del cielo
  (`client/shaders/cielo_planeta.gdshaderinc`).
- **TrueTERRAIN** (True-VFX; GPL-3.0 o posterior) — los arquetipos de relieve «alienígena» y «cárcavas» y los surcos
  por pendiente.
