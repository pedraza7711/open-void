# 🚀 MMO Espacial 3D (Godot 4 + Node.js WebSocket Server)

Universo Espacial MMO 3D autoritativo con vuelo 6-DOF, navegación por curvatura (Warp Drive), minería multisectorial, economía de ciudades planetarias, IA de combate pirata y hangar 3D navegable en 1ª persona.

---

## 🎮 Ejecutables y Scripts de Lanzamiento Rápido

Para jugar o administrar el proyecto, utiliza los siguientes archivos ejecutable `.bat` en la raíz del proyecto:

1. **`iniciar_servidor.bat`**: Arranca el servidor de red WebSocket Node.js (`ws://127.0.0.1:8080`) con simulación a 10 tick/s, persistencia en disco e Inteligencia Artificial de NPCs activa.
2. **`iniciar_juego.bat`**: Ejecuta el cliente 3D en **Godot 4** (`E:\godot naves\Godot_v4.7.2-stable_win64.exe`) con interfaz Sci-Fi, HUD y gráficos Vulkan.
3. **`parar_servidor.bat`**: Detiene limpiamente el proceso del servidor y libera el puerto 8080.
4. **`iniciar_admin.bat`**: Abre el **Mando de eventos** (`http://127.0.0.1:8090`), la app de administración aparte del juego. Ver más abajo.

---

## 💻 Ejecución por Consola / Comandos

### Servidor Node.js
```bash
cd server
node server.js
```

### Banco de Pruebas Unitarias
```bash
cd server
node tests/autenticacion_login.js
node tests/npc_ai_combat.js
node tests/contenido_superficie.js
```

### Cliente Godot 4
```bash
"E:\godot naves\Godot_v4.7.2-stable_win64.exe" --path client
```

---

## 🛰️ Mando de eventos (app de administración)

Una app **separada del juego** para programar sucesos del mundo. Escribes una idea general
("una banda pirata ataca el astillero y deja de llegar Pyroxeres") y la IA la desarrolla en
un plan: eventos concretos en una línea de tiempo, con sus textos, números y el porqué de
cada uno. Lo revisas, lo editas y lo mandas. El juego lo activa **a su hora**.

```bash
cd admin
npm install
node app.js
```

- **IA:** dos motores intercambiables, elegidos por `NAVES_IA_BACKEND`:
  - `anthropic` (por defecto) — Claude (`claude-opus-5`). Necesita `ANTHROPIC_API_KEY`.
  - `llamacpp` — un `llama-server` local, sin clave ni conexión a internet. Ver más abajo.

  Sin ninguno de los dos disponibles, la app funciona igual: los eventos se crean a mano.
- **Cómo llega al juego:** la app no toca el servidor. Deja cartas JSON en
  `server/data/buzon/`; el servidor las lee cada 5 s, las admite o rechaza con motivo y las
  archiva en `aceptados/` o `rechazados/`. El servidor es el único que escribe
  `eventos.json`. Si el juego está apagado, las cartas esperan.
- **Lo que ves es lo que entra:** la vista previa usa la misma función de admisión que el
  servidor (`server/buzon.js`) y el mismo catálogo del mundo (`server/data/mundo.json`, que el
  servidor escribe al arrancar). Cada recorte ("impacto 0,9 → 0,6") se enseña antes de mandar.
- **Límites de hoy:** el ejecutor (`server/eventos.js`) admite seis tipos de evento (hallazgo,
  escasez, batalla, patrulla, convoy, socorro), pero el catálogo que le describe a la IA
  (`admin/prompt.js`) solo conoce los tres primeros -patrulla/convoy/socorro los crea hoy el
  sorteo automático del servidor, no el administrador-. Ya funciona en los cuatro sistemas
  (Jita, Aura Prime, Amamake y Rens): la flota civil y las zonas de peligro miran el sistema
  de cada evento, no siempre Jita. Lo que la idea pida y el juego no pueda hacer sale listado
  como limitación. Un evento que ya ha empezado no se anula.
- **Bancos:** `node server/tests/buzon.js`, `node server/tests/buzon_en_juego.js`,
  `node admin/tests/plan.js` y `node admin/tests/ia_llamacpp.js` (ninguno usa la red: la IA se
  sustituye por un cliente falso), `node admin/tests/ia_llamacpp_en_vivo.js` (contra un servidor
  de verdad si hay uno escuchando; si no, se salta) y `node admin/tests/foto.js` para capturas.

### Motor local con llama.cpp, sin API ni clave

Para no depender de Anthropic -sin coste por petición, sin conexión, con el modelo que ya tengas
cargado-, arranca un `llama-server` (de [llama.cpp](https://github.com/ggml-org/llama.cpp)) y
apunta la app hacia él:

```bash
# 1. El servidor de inferencia, con el modelo que sea (ejemplo con uno pequeño y rápido).
#    NUNCA en el 8080: ese es el puerto del juego. Ver el aviso justo debajo.
llama-server -m "C:\ruta\al\modelo.gguf" --port 8081

# 2. La app, apuntando a ese motor
cd admin
set NAVES_IA_BACKEND=llamacpp
set LLAMACPP_URL=http://127.0.0.1:8081
node app.js
```

> ⚠️ **Nunca pongas `llama-server` en el puerto 8080.** Es el puerto del juego
> (`iniciar_servidor.bat`). En Windows, un bind específico a `127.0.0.1:8080` le roba las
> conexiones al bind comodín (`::`) del servidor de Node -los dos procesos pueden arrancar sin
> queja, así que el choque no se nota hasta que el CLIENTE intenta conectar y falla con un 415 en
> vez de con el juego-. Se vio en vivo: el cliente de Godot recibía "Invalid status code. Got
> '415'" porque un `llama-server` puesto sin querer en el 8080 le contestaba a él, no el juego.
> Si ya tienes uno corriendo en el 8080 por otra cosa, párenlo y vuelve a lanzarlo en otro puerto
> antes de jugar.

Variables (todas opcionales, con valores por defecto razonables):

| Variable | Por defecto | Qué hace |
|---|---|---|
| `LLAMACPP_URL` | `http://127.0.0.1:8081` | Dónde está el servidor de inferencia. |
| `LLAMACPP_THINKING` | apagado | `1` deja pensar al modelo antes de responder (más lento). |
| `LLAMACPP_TEMPERATURE` | `0.3` | Más bajo = más apegado al esquema y a las reglas del mundo. |
| `LLAMACPP_MAX_TOKENS` | `6000` | Sube esto si el plan sale cortado. |
| `LLAMACPP_TIMEOUT_MS` | `360000` (6 min) | Un modelo local es mucho más lento que la API. |

Dos cosas que se comprobaron contra un modelo real (Qwen3, razonador, 9B) antes de dar esto por
terminado, y que conviene saber si se usa otro modelo:

- **El pensamiento viene apagado por defecto.** Un modelo con razonamiento puede gastar todo el
  margen de tokens "pensando" en voz alta y no llegar a escribir el plan. Se probó: con 300
  tokens de margen no escribía ni una letra de la respuesta. `chat_template_kwargs:
  {enable_thinking: false}` es propio de las plantillas de Qwen3; en otro modelo que no lo
  reconozca, se ignora sin más.
- **Un modelo pequeño se equivoca en reglas de dominio que uno grande no se saltaría.** Con el
  esquema real, el mismo modelo produjo JSON perfectamente válido pero eligió una batalla entre
  dos facciones que no se disparan en los dos sentidos. Esto no lo cachea el backend -no tiene
  por qué saber de facciones-: lo cachea `Buzon.admite`, la MISMA función que usa el servidor
  para aceptar o rechazar la carta. Por eso conviene revisar siempre la vista previa antes de
  mandar, más con un modelo local que con uno grande.
- **El puerto 8080 es del juego, no lo compartas.** Se vio en vivo, no en teoría: con un
  `llama-server` puesto en el 8080 "por casualidad", el cliente de Godot se conectaba a él en
  vez de al juego y recibía un 415 en cuanto intentaba el saludo de WebSocket. Los dos servidores
  pueden arrancar sin ningún error -Windows deja coexistir un bind específico a `127.0.0.1` con
  uno comodín a `::`-, así que el fallo no avisa hasta que un cliente de verdad intenta conectar.

---

## 🗺️ Mapa de Características Destacadas
- **Navegación & Vuelo 6-DOF:** Física realista de inercia, warp drive directo a 250 m/s y puertas estelares multisectoriales (Jita, Aura Prime, Amamake, Rens).
- **Identidad & Autenticación:** Pantalla de Login y Registro con nombre de comandante y contraseña (`LoginPanel.gd`).
- **Hangar 3D en 1ª Persona:** Desembarco del piloto para caminar en 1ª persona (`WASD`) por la cubierta del hangar, inspección de nave y consolas de comercio (`HangarInterior.gd`).
- **Planetas & Superficie:** Generación de super-vetas de mineral concentrado (hasta x2.5 Riqueza), ruinas explorables y entrada en atmósfera con radar Sci-Fi.
- **Combate & IA Pirata:** Drones y Cruceros pirata con patrulla, detección por radar, maniobra táctica y ráfagas de torretas láser (`npc_ai.js`).
