# Sonidos que el juego espera y no existen

> **11/11/2026: ya están todos.** Se generaron con Stable Audio Open (`E:\SONIDOS IA`, `pedidos_juego.json`): 3 variantes de cada sonido suelto y 1 de cada bucle, 118 archivos. Para cambiar uno, se regenera con otra descripción y se pasa con `a_ogg.py`. Si haces tú alguno, déjalo con el mismo nombre y sustituye al generado.

Los pide `client/scripts/SonidoAmbiente.gd` (el sonido de superficie de los planetas). Mientras no estén, en esos
momentos no suena nada. Si dejas un archivo en la carpeta, **el juego lo encuentra solo**, sin cambiar código y aunque
la partida esté abierta: vuelve a mirar la carpeta cada 12 segundos.

## Dónde y cómo

- **Carpeta:** `client/assets/sonido/biomas/`
- **Formato:** `.ogg` (Ogg Vorbis). Mejor **mono**: estos sonidos se colocan alrededor del jugador en 3D.
- **Nombre:** exactamente el de la tabla, en minúsculas y sin acentos.
- **Variantes:** los sonidos sueltos y los pasos admiten varias versiones para que no se repitan:
  `nombre.ogg`, o `nombre_1.ogg`, `nombre_2.ogg`… hasta `nombre_12.ogg`. El juego elige una al azar cada vez. Con 3 o 4
  basta.
- **Bucles:** tienen que empalmar el final con el principio sin chasquido ni silencio.
- **Volumen:** el juego los baja a su nivel (−6 a −10 dB según el tipo). Déjalos bien nivelados, con el pico hacia
  −3 dBFS. Que no estén ya muy bajos como algunos ambientes de bioma de ahora.

## 1. Bucles (7)

| Archivo | Cuándo suena | Duración orientativa |
|---|---|---|
| `amb_costa.ogg` | Ambiente de la orilla del mar, de día y de noche: olas rompiendo, resaca | 10-20 s |
| `viento_suave.ogg` | Brisa suave cuando vas a pie | 10-20 s |
| `viento_fuerte.ogg` | Viento fuerte a mucha velocidad; el juego le sube el tono con la velocidad | 10-20 s |
| `ventisca.ogg` | Tormenta de nieve | 10-20 s |
| `roce_hierba.ogg` | Roce de la hierba al caminar por ella | 4-8 s |
| `latido.ogg` | Corazón del piloto bajo fuerza G. **Un latido por segundo** (60 ppm); el juego lo acelera con el esfuerzo | 1 s exacto |
| `respiracion_g.ogg` | Respiración forzada contra la fuerza G (inspirar, apretar, soltar) | 2-3 s |

## 2. Sonidos sueltos por bioma (10, con variantes)

| Archivo | Bioma | Cuándo |
|---|---|---|
| `pajaro_canto` | pradera y bosque | solo de día |
| `ave_sabana` | sabana | solo de día |
| `abeja_pasa` | pradera | de día: un insecto que pasa cerca y se aleja |
| `rafaga` | sabana, aurora, nieve, desierto, roca | una racha de viento suelta, 2-3 s |
| `rana` | pantano | croar suelto |
| `chapoteo` | pantano | algo que cae o salta en el agua |
| `burbuja` | pantano | burbujas que suben del barro |
| `esporas_puf` | setas | una seta que suelta esporas (soplido suave) |
| `seta_cruje` | setas | crujido de una seta gigante, blando y fibroso |
| `hielo_cruje` | aurora y nieve | grieta en el hielo (chasquido y zumbido metálico) |

## 3. Pisadas, caídas y posados (por suelo)

Hay tres sonidos para cada uno de los 9 suelos: **hierba, hierba_seca, barro, agua, nieve, musgo, roca, arena y metal**.
`metal` es opcional: son las cubiertas de las ciudades y el interior de la nave; si falta, ahí no suena nada.

| Archivo | Qué es | Duración |
|---|---|---|
| `paso_<suelo>` | Una pisada del piloto (con 4 variantes queda natural) | 0,2-0,4 s |
| `caida_<suelo>` | Caer de pie tras un salto: más pesado que un paso | 0,3-0,6 s |
| `posado_<suelo>` | El tren de aterrizaje de la nave apoyando en ese suelo: golpe grave y amortiguador | 1-2 s |

Ejemplos: `paso_hierba_1.ogg`, `paso_hierba_2.ogg`, `caida_roca.ogg`, `posado_arena_1.ogg`.

**En total:** 7 bucles, 10 sonidos sueltos y 27 de suelo (44 nombres; con variantes, unos 120 archivos).

## Si los haces con ElevenLabs

Con el **plan gratuito** no hay licencia comercial y piden atribución. Eso choca con publicar el juego con CC BY-SA, que
permite el uso comercial. Los sonidos que vuelvas a hacer con un **plan de pago** traen licencia comercial. Para los que
ya están en el juego y salieron del plan gratuito, ver `docs/INVENTARIO_TERCEROS.md`.

## Alternativa sintetizada

`python tools/sonidos_juego.py --nuevos` genera una versión sintetizada de todos estos (se probó el 10/11/2026 y se quitó
a petición del usuario). Sirve de relleno mientras no estén los definitivos. Hay una copia en el scratchpad de esa sesión
y se pueden regenerar en 15 segundos.
