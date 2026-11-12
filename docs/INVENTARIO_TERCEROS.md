# Inventario de material de terceros

Revisión del 10/11/2026, antes de publicar Open Void con licencia libre (código AGPL-3.0 y assets CC BY-SA 4.0).
Recorre `client/assets`, `blender`, `tools`, `naves`, `client/addons` y la voz de F5-TTS (`D:\FASE8 VOICE`).

Cómo leerlo:
- ✅ Se puede publicar.
- 🔁 Ya está sustituido; falta borrarlo.
- 🗑️ No lo usa el juego; se puede borrar.
- ⚠️ Hace falta tu respuesta o una decisión.

## 1. Lo que es nuestro (✅)

Todo esto sale de scripts del proyecto, sin modelos ni texturas ajenas:

- **Árboles** ([blender/arboles_propios.py](../blender/arboles_propios.py)) y **trastos de azotea** ([tools/blender_ciudad_azotea.py](../tools/blender_ciudad_azotea.py)), rehechos el 10/11.
- **Pueblos, interiores, ruinas, terminales, caminos, hitos, cuevas, maravillas y casas**: kits `pbi_`, `pn_`, `pt_`, `pe_`, `pm_`, `ru_`, `tp_`, `cm_`, `cv_`, de `tools/blender_*_kit.py` y `blender/maravillas.py`. Las texturas de las maravillas también se hornean ahí.
- **Estación, base, metro, decoración y cajas**: los `tools/blender_*.py`. Los iconos de decoración son fotos de esos modelos (`tests/deco_iconos.gd`).
- **Fauna**: yermón, estelero, cavador y tolmo (`blender/*.py`).
- **Bases y estaciones `scifi_*.glb`, buggy y astronauta**: `blender/asset_XX_*.py` y `blender/piloto_astronauta.py`.
- **Planetas, nubes, agua y cielo**: shaders propios.
- **Fondo del login** (`client/assets/ui/fondo_login.webp`): una captura del propio juego (confirmado el 12/11/2026).
- **Speeder, torretas y props espaciales**: carpeta `naves/`; el README de los props dice que todos los diseños son originales.

## 2. De terceros, con licencia que permite publicarlos (✅ con créditos)

| Qué | Dónde | Licencia | Qué hay que hacer |
|---|---|---|---|
| Fuentes Exo 2 y Rajdhani | `client/assets/fuentes` | SIL OFL 1.1 | Incluir `OFL.txt` junto a las fuentes |
| Cuerpo base de MakeHuman | `naves/personaje/fuentes_makehuman` | CC0 (assets) | Nada obligatorio; mencionarlo en los créditos |
| Animaciones de captura CMU (15 de las 33) | `naves/personaje` | Uso libre (CMU Graphics Lab) | Agradecimiento en los créditos |
| Rocas y asteroides hechos con RockForm | `blender/rockform`, `client/assets/rocas` | GPL-2.0 o posterior (addon) | Lo generado es nuestro; mencionar RockForm en los créditos |
| Ideas del cielo de Physical Atmosphere 2 | `client/shaders/cielo_planeta.gdshaderinc` | Python GPL-3.0; sus shaders con licencia propia (EULA) | Solo se tomaron fórmulas, no su código. GPL-3 es compatible con AGPL. Créditos |
| Recetas de relieve de TrueTERRAIN | `PlanetTerrain.gd`, `planet_terrain.gdshaderinc` | GPL-3.0 o posterior | Solo ideas y parámetros (arquetipos y surcos). Créditos |
| ~~Addon godot-codely~~ | — | — | **Quitado el 11/11/2026**: era ajeno y sin licencia; desactivado en el proyecto y apartado en `_copias/addon_godot_codely_2026-11-11` |
| Motor Godot (compilación propia en doble precisión) | `E:\godot_src` | MIT | Aviso de Godot en los créditos |

## 3. Ya sustituido: falta borrarlo (🔁)

| Qué | Dónde | Tamaño |
|---|---|---|
| Paquete de árboles de Rei | `blender/stylizedTreeGeneratorAssets_Rei` y su `.rar`, `blender/arboles_estilizados.py`, `client/assets/vegetacion/arboles_estilizados.glb`, `hojas_estilizadas.png` | ~45 MB |
| Colección low-poly descargada | `blender/Low-Poly_Tree_Collection_01_*.blend`, `client/assets/vegetacion/arboles_bosque.glb`, `arboles_lowpoly.glb` y sus paletas `.png` | ~25 MB |
| Copias de seguridad con material ajeno | `_copias/` entera (incluye las azoteas de CyberScape) | — |

Al borrarlos también hay que quitar del código `ARBOLES=rei` y `SIN_ESTILIZADOS=1`, que dejarían de tener qué cargar.

## 4. No lo usa el juego: se puede borrar (🗑️)

| Qué | Dónde | Tamaño | Licencia |
|---|---|---|---|
| The City Generator | `blender/City_Generator_Addon` | 1,4 GB | «Royalty Free» (comprado) |
| Physical Open Waters | `blender/physical-open-waters` | 9 MB | Addon de pago de Physical Addons |
| Physical Atmosphere 2 (el addon entero) | `blender/Blender - Physical Atmosphere2 v3.0.9` | 95 MB | GPL + EULA |
| TrueTERRAIN (addon y pruebas) | `blender/true_terrain`, `tt_hornear`, `tt_erosion` | 280 MB | GPL-3 |
| Addon RockForm | `blender/rockform`, `rockform_rocas.blend` | 196 MB | GPL-2+. **Ojo:** `rocas_rockform.py` y `asteroides_rockform.py` lo necesitan para regenerar las rocas. Si se borra, el `.glb` sigue valiendo, pero ya no se pueden rehacer |

Ninguno de estos va en el `.pck` del juego. Basta con dejarlos fuera de lo que se publique; borrarlos solo libera espacio.

## 5. Necesito tu respuesta (⚠️)

1. **Sonidos y música:** desde el 11/11/2026 todos los sonidos del juego son de **Stable Audio Open** (propios, CC BY-SA, «Powered by Stability AI»); los de ElevenLabs se sustituyeron uno a uno, con el mismo volumen medio. De ElevenLabs solo queda la música de fondo `espacio_retro_80.mp3`, excluida de la licencia en LICENCIAS.md (los 7 archivos que el juego no usaba se borraron el 11/11). Originales en `_copias/sonidos_elevenlabs_2026-11-10`.
2. **Voces del juego (F5-TTS).** **Respuesta (10/11):** las voces de referencia no son de nadie, salvo la tuya, modificada para hacer los distintos personajes. Con eso el permiso está resuelto. Queda la **licencia de los modelos** (consultada el 10/11 en Hugging Face):
   - `SWivid/F5-TTS` (motor `f5-english`, las voces inglesas): **CC BY-NC 4.0**, sin uso comercial.
   - `jpgallegoar/F5-Spanish` (las voces en español): la ficha se contradice. La etiqueta dice CC BY-NC 4.0 y el texto dice CC0. Además está afinado a partir del modelo base, que es NC.
   - No está claro si el audio que sale de un modelo NC hereda la restricción, así que lo prudente es tratarlo como NC. **Propuesta:** publicar las voces aparte, en su carpeta, con licencia CC BY-NC 4.0 y un aviso. El resto del juego sigue con CC BY-SA. Si algún día se quiere todo libre, hay que regenerarlas con un motor de pesos libres (por ejemplo Kokoro, Apache-2.0, aunque no clona voces).
3. **La nave Cendal Laborer** (`naves/nave_freelancer_max`). **Respuesta (10/11):** por dentro no se parece en nada a la Freelancer MAX; por fuera, un poco. Riesgo bajo. Para quedar tranquilos se puede alejar algo más el exterior (proporciones de las góndolas, alas, morro) y quitar del README la mención a Star Citizen y sus referencias.
5. ~~Minerales con nombres de EVE Online~~: **renombrados el 11/11/2026** (Veldspar → Feldespato, Scordite → Corindón, Pyroxeres → Piroxeno; en inglés Feldspar, Corundum, Pyroxene). Las partidas guardadas se convierten solas al arrancar el servidor (`server/migraciones.js`, con copia en `data/_antes_minerales_2026-11-11`).
4. ~~Scripts con nombres de franquicias~~: **borrados el 10/11** (`build_drake_cutlass*.py`, `build_starcitizen_ship.py`, `build_eve_ship.py`, `build_eve_heavy_cruiser.py`). `client/assets/ship_player.glb` queda; es geometría propia que solo sirve de respaldo.

## 6. Para publicar

Hecho el 10/11/2026:
- [LICENSE](../LICENSE) (AGPL-3.0, texto oficial) y [LICENSE-ASSETS](../LICENSE-ASSETS) (CC BY-SA 4.0, texto oficial).
- [LICENCIAS.md](../LICENCIAS.md): qué licencia va con cada parte (código, assets, voces con CC BY-NC, fuentes con OFL).
- [CREDITOS.md](../CREDITOS.md) con todo lo de la sección 2, y [TRADEMARK.md](../TRADEMARK.md) con la política del nombre.
- `client/assets/fuentes/OFL_Exo2.txt` y `OFL_Rajdhani.txt`.
- `.gitignore` con una sección de publicación: copias, capturas, datos de jugadores, addons de terceros y lo sustituido.
- Quitadas las menciones a Star Citizen (README y generador de la nave) y a EVE Online (README raíz).

Pendiente:
- Borrar lo de la sección 3 (o dejarlo solo fuera del repositorio, como ya hace el `.gitignore`).
- Crear el repositorio git (el proyecto aún no lo es) y revisar lo primero que se suba.
