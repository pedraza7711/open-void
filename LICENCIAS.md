# Licencias de Open Void

Copyright © 2026 Christian Pedraza y colaboradores.

Open Void es un juego libre y gratuito. Cualquiera puede estudiarlo, modificarlo, mejorarlo y compartirlo, con
estas condiciones según la parte del proyecto:

| Parte | Licencia | Archivo |
|---|---|---|
| **Código**: cliente (`client/scripts`, shaders), servidor (`server`), herramientas y generadores (`tools`, `blender/*.py`, `naves/**/*.py`) | **GNU AGPL v3.0** | [LICENSE](LICENSE) |
| **Assets propios**: modelos, texturas, sonidos y música generados por los scripts del proyecto | **CC BY-SA 4.0** | [LICENSE-ASSETS](LICENSE-ASSETS) |
| **Lo que queda de ElevenLabs**: la música de fondo y 7 archivos sin usar (lista abajo) | **Excluidos**: sin licencia para redistribuir ni modificar | Ver más abajo |
| **Voces** (`client/assets/sonido/locutor_carreras`, `sonido/viajeros`, y las que genera el servidor de voz) | **CC BY-NC 4.0** (sin uso comercial) | Ver más abajo |
| **Fuentes** Exo 2 y Rajdhani | **SIL OFL 1.1** | `client/assets/fuentes/OFL_*.txt` |
| **Nombre «Open Void» y su logo** | No se ceden | [TRADEMARK.md](TRADEMARK.md) |

## Qué significa en la práctica

- **AGPL v3 (código):** puedes usar, modificar y redistribuir el código, también en un servidor propio. Si
  distribuyes el juego modificado o lo ofreces en red, tienes que publicar tu código con la misma licencia,
  conservar los avisos de autoría y decir qué cambiaste.
- **CC BY-SA 4.0 (assets):** puedes usar y transformar los modelos, sonidos y texturas, citando la autoría
  («Open Void, Christian Pedraza y colaboradores») y compartiendo lo derivado con la misma licencia.
- **Voces, CC BY-NC 4.0:** se generan con modelos de F5-TTS cuyos pesos solo permiten el uso no comercial. Las
  voces de referencia son del autor (modificadas para cada personaje) o sintéticas. Puedes usarlas en forks
  gratuitos; para un uso comercial hay que sustituirlas.
- **Lo que queda de ElevenLabs:** se hizo con el plan gratuito de ElevenLabs, que no da derechos comerciales ni
  deja ceder una licencia libre. Por eso **no va con CC BY-SA** ni con ninguna otra licencia de este proyecto. Viene
  solo para que el juego oficial suene completo, y un fork que se venda tiene que sustituirlo. Son estos archivos:
  - `client/assets/musica/espacio_retro_80.mp3`, la música de fondo.
  - Cinco grabaciones que el juego ya no carga, de las que salieron los primeros bucles de motor:
    `client/assets/musica/atmosfera.mp3`, `ocean_open_water…mp3`, `thruster_atmosfera.mp3`,
    `thruster_espacio.mp3` y `trhuster_ocean.mp3`.
  - Dos disparos que el juego tampoco carga: `client/assets/sonido/laser_blaster_single.mp3` y
    `pistol_blaster_shot…mp3`.

  Todo lo demás de `client/assets/sonido/`, salvo las voces (motores, ambiente de la nave, puertas, esclusa, armas, misiles, lechos de
  bioma, pasos, fauna…) se rehízo el 11/11/2026 con Stable Audio Open y es CC BY-SA como los demás assets
  («Powered by Stability AI»).
- **Atribución:** la autoría del trabajo original y la lista de [CREDITOS.md](CREDITOS.md) tienen que
  conservarse en cualquier copia o versión derivada.

Lo que no se puede hacer es quitar la autoría ni presentar el juego como propio. Tampoco se puede usar el
nombre «Open Void» para un juego modificado (ver [TRADEMARK.md](TRADEMARK.md)).
