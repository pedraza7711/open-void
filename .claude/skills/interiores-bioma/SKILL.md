---
name: interiores-bioma
description: Crea interiores PROCEDURALES visitables (cantina, tienda u otros locales) para los pueblos de un bioma (nieve, volcán, selva, templado...) a partir de fotos o láminas de referencia de interiores, igual que se hizo en el desierto: edificios huecos con varias variantes, un kit de piezas de interior en Blender (prefijo propio), un generador por semilla en el servidor que decide planta, distribución, colores y decoración, y el montaje en el cliente con LocalPueblo.gd. Úsala cuando el usuario traiga imágenes de interiores para otro bioma, pida que la cantina o la tienda de un tipo de pueblo cambien en cada pueblo, quiera un local nuevo visitable, o al tocar server/interiores.js, tools/blender_pueblo_interior_kit.py o client/scripts/LocalPueblo.gd.
argument-hint: "<bioma> [local] (y pegar las imágenes de referencia de los interiores)"
---

# Interiores procedurales por bioma

El argumento es el bioma (p. ej. `nieve`) y, opcional, el local (`cantina`, `tienda`, u otro nuevo).
El usuario suele pegar fotos o láminas de interiores en el mismo mensaje: son la guía visual de
materiales, muebles, luz y ambiente. **Responde siempre en español** y manda capturas, no descripciones
(el usuario lo sigue desde el móvil).

## 0. Antes de nada (lee, no redescubras)

1. Memorias: `pueblos-desierto.md` (sección «Cantina y tienda por dentro» e «Interiores procedurales»),
   la del pueblo del bioma (p. ej. `pueblos-nieve.md`), `cantina-carreras.md`, `tragaperras-cantina.md`,
   `blender-mcp.md`, `imagenes-en-movil.md`, `sin-nombres-de-franquicias.md`.
2. La guía `docs/guia_pueblos_por_bioma.md`, sección 4 entera (sobre todo «Interiores visitables»).
3. El sistema del desierto, que es la plantilla:
   - `tools/blender_pueblo_kit.py` → `Bloque.hueco` / `_bloque_hueco()` (cáscara hueca y sus anclas),
     `cantina()`, `cantina_b()`, `cantina_c()`, `tienda()`, `tienda_b()`, `tienda_c()`, `arco_placa()`,
     `_une_materiales()`, `genera_solo()`.
   - `tools/blender_pueblo_interior_kit.py` → kit `pbi_` (decorador `@pieza(nombre, enganche, tenible)`,
     materiales neutros `tela`, `tela_osc`, `cal`, `genera_interior()` que mezcla en kit.json).
   - `server/interiores.js` → generador puro (`Sala`, `cascaron`, `cantina`, `tienda`, `arcada`, `adornos`,
     `faroles`); `server/pueblos.js` (`VARIANTES`, `LOCAL`, `p.dentro = Interiores.genera(...)`, vedas
     delante de puertas y mostradores); `server/puestos.js localesDe`; `server/locales_pueblo.js`.
   - `client/scripts/LocalPueblo.gd` (`_monta_sala` con MultiMesh por pieza y tinte por instancia;
     `_monta_sala_fija` para pueblos con interior fijo), `PuebloDesierto._monta_locales`.
   - Bancos: `node server/tests/interiores.js`, `node server/tests/locales_pueblo_en_juego.js`,
     `PUEBLO=dia SCRIPT=pueblo_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js`.
4. Comprueba si hay OTRAS SESIONES tocando los mismos archivos (la nieve usa `LocalPueblo.gd` y
   `PuebloDesierto.gd`): mira las notas compartidas y `grep` antes de editar; nunca pises su código
   (`pn_*` sigue con interior fijo hasta que se migre).

## 1. Preguntar primero (AskUserQuestion, 2-4 preguntas)

- **Qué cambia por pueblo**: solo el interior, o también el edificio (2-4 variantes de cáscara por local).
- **Plantas**: solo planta baja (lo recomendado) o altillo/terraza con escalera.
- **Contenido**: fijo y varía la cantidad (cantina: barra + tele + 2-5 tragaperras; tienda: chatarrero) o
  que también cambie (cantinas sin tele, tiendas de otro género). Si es un local NUEVO (posada, taller,
  enfermería…): qué se hace dentro y con qué servidor habla (como `chatarrero.js`).
- **Estilo** de las fotos: confirma 2-3 rasgos que vas a copiar (p. ej. «madera oscura y piedra, chimenea,
  pieles en el suelo, luz de vela»). **Sin animales** salvo que el usuario diga lo contrario; **sin nombres
  de franquicias**.

## 2. Leer las fotos de referencia

Saca de cada imagen, por escrito y antes de modelar, una ficha corta:
- **Envolvente**: material de muros/techo/suelo, alto de techo, vigas, columnas, arcos, nichos, ventanas.
- **Mobiliario fijo** (va contra la pared: barra, botellero, estanterías, bancos de obra, chimenea…) y
  **suelto** (mesas, sillas/cojines, alfombras, vitrinas…).
- **Paleta**: 4-6 paletas (pared, zócalo, telas) — las telas y enlucidos se tiñen por instancia.
- **Luz**: tipo de lámpara (farol colgado, candil, apliques, chimenea) y color.
- **Atrezo** que da carácter (3-6 piezas).
Cada cosa se convierte en una pieza del kit o en una regla del generador.

## 3. Kit de interior en Blender (`tools/blender_pueblo_interior_<bioma>_kit.py`, prefijo propio)

- Ejecuta el kit de fuera del bioma (`exec` con `SOLO_CONSTRUIR=True`) para reutilizar `G`, `material`,
  `objeto_blando`, `_une_materiales`, `exporta`, `arco_placa` y sus helpers; copia la estructura de
  `blender_pueblo_interior_kit.py` (decorador `@pieza`, `ENGANCHE`, `TEÑIBLES`, `genera_interior()` que
  **mezcla** `interior.enganche` y `interior.tenibles` en el kit.json del bioma, nunca los reemplaza).
- **Convenciones (no las cambies):** ejes de Godot, metros. `suelo`: origen en el centro de la huella;
  `pared`: origen en la cara de la pared, la pieza sale a -Z (hacia la sala); `techo`: y = 0 es el techo y
  cuelga hacia -Y. Huella **centrada** en el origen (si no, el generador la saca de la sala).
- **Piezas estirables a escala 1** (enlucido, zócalo, moldura, cielo, viga, pilar, arco, ventana): el
  generador las estira con `e`.
- **Teñibles**: modeladas SOLO con neutros (`tela`, `tela_osc`, `cal`); si una pieza mezcla madera y tela,
  sepárala en dos (poyo de obra + colchón). El tinte multiplica todo el color de vértice.
- **Suelos**: parches de 1 × 1 m (2-3 estilos); el cliente embaldosa la sala.
- **Anclas**: `luz` en cada lámpara; `tele` en la pantalla; lo demás lo pone el generador.
- **Solidos** (`g.solido`) en todo lo que estorba al andar; nada en alfombras ni en lo colgado.
- Revisa cada grupo en un render (`vista`: cámara en +Y de Blender para ver -Z de Godot; nodo Attribute
  «Col» al material unido para ver el color de vértice; sol a (48°, 0, 140°) o las fachadas salen del color
  del cielo) y compáralo con las fotos. Exporta y comprueba que el GLB tiene varias primitivas (barro +
  brillos).
- Si el MCP no responde, exporta en segundo plano:
  `"E:/BLENDER/blender.exe" -b --factory-startup --python <script> -- <piezas,separadas,por,comas>`.

## 4. Cáscaras (edificios huecos) en el kit de fuera del bioma

- `Bloque.hueco = {e, techo, huecos: [(xa, xb, ya, yb)], reserva: [...]}` en el bloque de la planta baja:
  `_bloque_hueco` hace muros con grueso, forjado y huecos de verdad, y deja las anclas `sala` y `abertura`.
- Deja además `puerta` (0,6 m fuera), `vdentro` [x, y0, z, ancho, y1] por cada ventana que deba verse
  desde dentro, y `puestero` si el local atiende por un mostrador a la calle.
- **Nada del exterior puede caer dentro de la sala** (escaleras de mano, barriles, toldos): ponlo por
  fuera con `g.push(..., lado)`.
- Arcos y polígonos cóncavos: **nunca** como una sola cara (se triangula mal); usa `arco_placa` (tramos de
  cuatro lados) y limita la flecha a lo que cabe.
- Registra las variantes en `VARIANTES` del generador del pueblo y elige con **un azar aparte**
  (`rng(semilla ^ constante)`): el plano del resto del pueblo no debe cambiar.

## 5. Generador (`server/interiores_<bioma>.js` o generalizar `server/interiores.js` con un ESTILO)

Lo preferible: **generalizar** `interiores.js` con una tabla de estilos (prefijo de piezas, paletas,
suelos, reglas por local) en vez de copiarlo. Debe:
- leer la cáscara (anclas) con `Sala` y repartir con su rejilla de 0,25 m y los tramos de pared;
- reservar SIEMPRE el paso de cada puerta (2,8 m), lo de delante de los mostradores y las ventanas;
- poner primero lo grande y obligatorio (barra, tele, mostrador), luego máquinas, arcada, asientos,
  poyos, adornos y luces; las luces lejos de pilares;
- devolver `{sala, paleta, suelo, alza, piezas, anclas, solidos}` (formato en la cabecera de
  `interiores.js`); el suelo NO va pieza a pieza (pesa demasiado en el plano: el cliente lo embaldosa);
- subir el suelo de la sala `ALZA` (0,12 m) por encima de la «tierra pisada» del pueblo;
- ser determinista por semilla y no consumir el azar del pueblo.
- En `pueblos*.js`: `p.dentro = Interiores.genera(n, semilla ^ ...)` al poner la pieza, y vedar con
  `ocupa.marca` la entrada y el mostrador (sin consumir azar).
- `puestos.localesDe` y `locales_pueblo.js` deben reconocer las piezas (regex `LOCAL`) y el radio sale de
  la huella.

## 6. Cliente

- `LocalPueblo.gd` ya monta cualquier `p.dentro` (MultiMesh por pieza, tinte con
  `set_instance_color(Color.html(t).srgb_to_linear())`, colisión con las cajas del kit giradas y
  estiradas, tragaperras giradas, tele girada). Si el bioma tiene otro prefijo de kit, comprueba que
  `PuebloDesierto.kit()`/`malla()` lo encuentran (kit.json y carpeta de assets del bioma).
- `PuebloDesierto._monta_locales` reconoce las piezas con la regex `LOCALES`: añade el prefijo nuevo.
- `tipo` del local: `_n.contains("_cantina")` (sirve para variantes `_b`, `_c`).
- Un local nuevo (no cantina ni tienda): añade su tipo, su aviso y su [E] en `LocalPueblo` y su servidor.

## 7. Rendimiento (objetivo: la sala como la calle; medido en el desierto)

- Todo lo de dentro **sin sombra**; la sala solo se dibuja a menos de 45 m.
- Máx. 7 luces de sala encendidas (las más centradas).
- La tele: monta un circuito entero en su mundo propio; en los pueblos va a 854×480, 15 Hz, sin sombras ni
  MSAA, sin monitores, y **solo se anima mientras se mira** a menos de 16 m (`_tele_si_la_miras`).
- Tragaperras: repintan a 30 Hz girando y 4 Hz quietas; sin luz propia ni sombra dentro.
- Mide con `LOCAL_SIN=tele,traga,gente,luces` para aislar costes. Con otras sesiones usando la máquina
  las medidas varían ±10 fps: compara siempre en la misma pasada.

## 8. Pruebas (todas en verde antes de dar por hecho)

- `node server/tests/interiores.js` (amplíalo con las cáscaras del bioma): determinista, todo dentro de la
  sala, nada tapa la puerta, lo obligatorio presente, todas las paletas y suelos, toda pieza usada tiene
  glb y todas las del kit se usan.
- `node server/tests/locales_pueblo_en_juego.js` (con un pueblo del bioma), `node server/tests/puestos.js`,
  `PUEBLO=1 node server/tests/cajas_en_juego.js`, y los de cantina/tragaperras si se tocan.
- Banco real del bioma con fotos dentro (el de `pueblo_real.gd` es genérico: puertas, tragaperras, barra,
  tele y chatarrero salen de las anclas). Saca **dos pueblos distintos** para enseñar la variedad.
- `"E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --import` tras exportar GLB.

## Hecho cuando

- Cada pueblo del bioma tiene su cantina y su tienda (o el local nuevo) distintas, se entra y se sale
  andando, todo funciona (tragaperras, tele, barra, chatarrero) y las fotos se parecen a las referencias.
- Los tests pasan y los fps dentro no bajan de forma apreciable respecto a la calle.
- Memoria del bioma y guía (`docs/guia_pueblos_por_bioma.md`, sección 4) al día con lo aprendido.
