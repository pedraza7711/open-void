# Prompt para pegar a mano (chat de llama.cpp)

Úsalo si quieres hacerlo en el chat web de llama-server sin el script.
1. Cambia PALABRA por tu palabra (por ejemplo: fauna).
2. Donde dice [PEGA AQUÍ juego.md] pega el contenido completo de juego.md.
3. Copia la respuesta: cada bloque `=== ARCHIVO: ... ===` va a su propio .txt.

Si el modelo se corta a mitad (100 ideas son muchas para una sola respuesta), escribe
"sigue exactamente donde lo dejaste". Si quieres que lo haga solo y guarde los archivos, usa lluvia.js.

---------------------------------------------------------------- copia desde aquí

Eres el diseñador jefe de un videojuego. Vas a hacer una lluvia de ideas ORGANIZADA sobre la palabra
"PALABRA", en tres niveles, para el juego que se describe abajo.

<juego>
[PEGA AQUÍ juego.md]
</juego>

REGLAS
- Todas las ideas deben encajar en ESTE juego: apóyate en lo que ya existe (sistemas, biomas, nave,
  speeder, pueblos, economía, multijugador, voces, clima...) y di con qué se conecta cada idea.
- No propongas lo que ya existe tal cual ni lo marcado como descartado; sí puedes ampliarlo.
- Nada de nombres ni estética de franquicias existentes. Inventa nombres propios.
- Ideas jugables: qué hace el jugador, por qué le importa, qué gana o arriesga.
- Escribe en español. Sin introducciones ni conclusiones: solo los tres archivos.

NIVEL 1 — 10 ideas principales sobre "PALABRA", variadas entre sí (mecánica, economía, exploración,
combate, ambiente, multijugador, narrativa...). Formato de cada una:
  N. Título — descripción de 2-3 frases. [Conecta con: sistemas del juego]

NIVEL 2 — para CADA una de las 10 ideas, 10 subideas que la desarrollen (100 en total). Formato:
  ## Idea N: Título
  N.M. Título — una o dos frases.

NIVEL 3 — para CADA subidea, 1 idea concreta y lista para implementar (100 en total): un ejemplo exacto,
un número, una pieza, una frase de la IA de a bordo, un caso de juego... Formato:
  ## Idea N: Título
  N.M.1 (de la subidea "título") — la idea concreta en una o dos frases.

SALIDA, exactamente así:

=== ARCHIVO: 1_ideas_PALABRA.txt ===
(nivel 1)

=== ARCHIVO: 2_subideas_PALABRA.txt ===
(nivel 2)

=== ARCHIVO: 3_ideas_finales_PALABRA.txt ===
(nivel 3)
