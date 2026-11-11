#!/usr/bin/env node
// Árbitro adversarial: elige la mejor de las ideas finales de una lluvia de ideas, la mejora
// y explica por qué gana. Usa el mismo llama-server que lluvia.js.
//
//   node arbitro.js fauna
//   node arbitro.js "clima extremo" --url http://127.0.0.1:8080 --por-grupo 2
//
// Lee  salidas/<palabra>/3_ideas_finales.txt
// Deja salidas/<palabra>/4_arbitro.txt
//
// Cómo decide (para que no gane la primera que lea ni la más bonita de escribir):
//   1. Eliminatoria: un juez puntúa cada grupo (las ideas de cada idea principal) y pasan las mejores.
//   2. Fiscal: a cada finalista la ataca un fiscal que busca sus fallos más graves.
//   3. Semifinal: el juez ve finalistas + ataques (en orden barajado) y elige 3.
//   4. Defensa: cada una de las 3 responde a su fiscal; el juez final elige la ganadora.
//   5. Mejora: se mejora la ganadora, el fiscal ataca la versión mejorada y se vuelve a mejorar.
//   6. Veredicto: por qué es la mejor frente a las otras finalistas.

const fs = require("fs");
const path = require("path");

// ---------- argumentos ----------
const args = process.argv.slice(2);
function opcion(nombre, porDefecto) {
  const i = args.indexOf(nombre);
  if (i === -1) return porDefecto;
  const v = args[i + 1];
  args.splice(i, 2);
  return v;
}
const URL_LLAMA = (opcion("--url", process.env.LLAMA_URL || "http://127.0.0.1:8080")).replace(/\/$/, "");
const POR_GRUPO = Math.max(1, parseInt(opcion("--por-grupo", "2"), 10) || 2);
const MAX_TOKENS = parseInt(opcion("--max-tokens", "6000"), 10);
const PALABRA = args.join(" ").trim();

if (!PALABRA) {
  console.log("Uso: node arbitro.js <palabra> [--url http://127.0.0.1:8080] [--por-grupo 2]");
  process.exit(1);
}

const carpetaNombre = PALABRA.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
  .replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, "") || "palabra";
const SALIDA = path.join(__dirname, "salidas", carpetaNombre);
const ENTRADA = path.join(SALIDA, "3_ideas_finales.txt");
if (!fs.existsSync(ENTRADA)) {
  console.error(`No encuentro ${ENTRADA}. Primero ejecuta: node lluvia.js "${PALABRA}"`);
  process.exit(1);
}
const JUEGO = fs.readFileSync(path.join(__dirname, "juego.md"), "utf8");

// ---------- leer las ideas finales ----------
// Formato que escribe lluvia.js:
//   ## Idea 3: Título — descripción
//     3.4.1 (Título de la subidea) texto de la idea final
function leerIdeas(texto) {
  const grupos = [];
  let actual = null;
  for (const l of texto.split(/\r?\n/)) {
    const g = l.match(/^##\s*Idea\s+(\d+):\s*(.+)$/);
    if (g) { actual = { n: g[1], titulo: g[2].trim(), ideas: [] }; grupos.push(actual); continue; }
    const m = l.match(/^\s*(\d+\.\d+\.\d+)\s+(?:\(([^)]*)\)\s*)?(.+)$/);
    if (m && actual) actual.ideas.push({ id: m[1], sub: (m[2] || "").trim(), texto: m[3].trim(), grupo: actual.titulo });
  }
  return grupos.filter((g) => g.ideas.length);
}
const GRUPOS = leerIdeas(fs.readFileSync(ENTRADA, "utf8"));
const TODAS = GRUPOS.flatMap((g) => g.ideas);
const POR_ID = Object.fromEntries(TODAS.map((i) => [i.id, i]));
if (!TODAS.length) { console.error("No he podido leer ninguna idea en " + ENTRADA); process.exit(1); }

// ---------- modelo ----------
async function preguntar(prompt, temperatura) {
  const r = await fetch(URL_LLAMA + "/v1/chat/completions", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      messages: [{ role: "user", content: prompt }],
      temperature: temperatura, top_p: 0.95, max_tokens: MAX_TOKENS, stream: false,
    }),
  });
  if (!r.ok) throw new Error(`llama-server respondió ${r.status}: ${await r.text()}`);
  const j = await r.json();
  return (j.choices?.[0]?.message?.content || "")
    .replace(/<think>[\s\S]*?<\/think>/gi, "")
    .replace(/<\|channel\|?>thought[\s\S]*?<channel\|>/gi, "")
    .replace(/\*\*/g, "")
    .trim();
}

const CONTEXTO = `Este es el videojuego para el que se juzgan las ideas:

<juego>
${JUEGO}
</juego>

Las ideas salen de una lluvia de ideas sobre la palabra "${PALABRA}".`;

const CRITERIOS = `CRITERIOS (de 1 a 10 cada uno):
- DIVERSION: ¿da al jugador algo nuevo y divertido que hacer, decidir o arriesgar?
- ENCAJE: ¿aprovecha y conecta sistemas que YA existen en el juego (nave, speeder, pueblos, clima, economía, multijugador...)?
- ORIGINALIDAD: ¿es fresca y no un tópico ni algo que el juego ya tiene?
- VIABILIDAD: ¿se puede hacer con lo que ya hay sin rehacer el juego? (procedural por semilla, kits de Blender, voces F5)
- DURACION: ¿se juega muchas veces, da historias entre jugadores, o se agota en una tarde?
- SIMPLICIDAD (CUENTA DOBLE): ¿se entiende en una frase, la puede hacer el equipo en pocos días y el
  jugador la pilla sin tutorial? 10 = pequeña y clara; 1 = un sistema nuevo con jerga, monedas,
  fragmentos, nodos o pantallas nuevas.
Desconfía de las ideas que solo suenan bien o son rebuscadas: premia lo sencillo, concreto y jugable.
Entre una idea pequeña que se nota y una grande y enrevesada, gana la pequeña.
OJO CON LOS INVENTOS: solo existe lo que aparece en <juego>. Si una idea da por hecho un sistema, criatura,
objeto o pantalla que NO está ahí (por ejemplo un "registro de vuelo" o un animal con nombre nuevo), eso
es algo NUEVO que hay que construir: no suma ENCAJE y resta VIABILIDAD.`;

const REGLA_INVENTOS = `Solo existe lo que aparece en <juego>. Si una idea da por hecho algo que no está ahí, trátalo como
algo NUEVO que hay que construir, nunca como un sistema existente.`;

const ficha = (i) => `[${i.id}] ${i.texto}\n    (rama: ${i.grupo}${i.sub ? " / " + i.sub : ""})`;

// Ids "N.N.N" que aparecen tras una etiqueta (ELEGIDAS:, GANADORA:), solo los que existen.
function idsTras(texto, etiqueta, validos) {
  const m = texto.match(new RegExp(etiqueta + "\\s*:?\\s*([^\\n]+)", "i"));
  if (!m) return [];
  return [...new Set((m[1].match(/\d+\.\d+\.\d+/g) || []).filter((id) => validos.includes(id)))];
}

// Si el modelo no escribe bien ELEGIDAS, ordena por las puntuaciones "id ... TOTAL nn".
function porTotales(texto, validos) {
  const tot = {};
  for (const l of texto.split(/\r?\n/)) {
    const id = (l.match(/\d+\.\d+\.\d+/) || [])[0];
    const t = l.match(/TOTAL\s*[:=]?\s*(\d+)/i);
    if (id && t && validos.includes(id)) tot[id] = Math.max(tot[id] || 0, +t[1]);
  }
  return Object.keys(tot).sort((a, b) => tot[b] - tot[a]);
}

async function elegir(prompt, etiqueta, validos, n) {
  for (let intento = 1; intento <= 3; intento++) {
    const r = await preguntar(prompt, 0.3);
    let ids = idsTras(r, etiqueta, validos);
    if (ids.length < n) ids = [...new Set([...ids, ...porTotales(r, validos)])];
    if (ids.length >= n) return { ids: ids.slice(0, n), texto: r };
    console.log(`  no entendí la elección (${intento}/3), repito…`);
    if (intento === 3) return { ids: [...ids, ...validos.filter((v) => !ids.includes(v))].slice(0, n), texto: r };
  }
}

function barajar(a) {
  const b = a.slice();
  for (let i = b.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [b[i], b[j]] = [b[j], b[i]]; }
  return b;
}

const sangrar = (t) => t.split("\n").map((l) => "    " + l).join("\n");

// ---------- el torneo ----------
async function main() {
  console.log(`Árbitro: ${TODAS.length} ideas en ${GRUPOS.length} grupos → ${path.join(SALIDA, "4_arbitro.txt")}`);
  const informe = { eliminatoria: [], fiscal: {}, defensa: {} };

  // 1. Eliminatoria por grupo
  const finalistas = [];
  for (const g of GRUPOS) {
    console.log(`1/6 Eliminatoria, grupo ${g.n} (${g.ideas.length} ideas)…`);
    const ideas = barajar(g.ideas);
    const validos = ideas.map((i) => i.id);
    const { ids, texto } = await elegir(`${CONTEXTO}

Eres un JUEZ exigente de diseño de juegos. Puntúa estas ideas (rama: ${g.titulo}).

${CRITERIOS}

IDEAS:
${ideas.map(ficha).join("\n")}

Para CADA idea escribe una línea así:
id | DIVERSION x | ENCAJE x | ORIGINALIDAD x | VIABILIDAD x | DURACION x | SIMPLICIDAD x | TOTAL (suma, con SIMPLICIDAD dos veces) | motivo en una frase
Y al final, en una línea sola, las ${POR_GRUPO} mejores:
ELEGIDAS: id, id`, "ELEGIDAS", validos, Math.min(POR_GRUPO, validos.length));
    finalistas.push(...ids);
    informe.eliminatoria.push({ grupo: g, ids, texto });
  }

  // 2. Fiscal contra cada finalista
  for (const [k, id] of finalistas.entries()) {
    console.log(`2/6 Fiscal contra ${id} (${k + 1}/${finalistas.length})…`);
    informe.fiscal[id] = await preguntar(`${CONTEXTO}

Eres el FISCAL: tu trabajo es tumbar esta idea. Sé duro pero justo, nada de quejas genéricas.

IDEA:
${ficha(POR_ID[id])}

Escribe:
FALLOS: los 3 problemas más graves (rebuscada o difícil de explicar, aburrida, ya existe, no encaja, imposible de hacer, rompe la
economía, frustra al jugador, se agota rápido, se puede abusar en multijugador...), uno por línea.
PEOR CASO: cómo sale mal en una partida real, en dos frases.
INVENTADO: lo que la idea da por existente y NO aparece en <juego> (sistemas, criaturas, pantallas,
objetos), separado por comas, o "nada".
GRAVEDAD: un número del 1 (casi perfecta) al 10 (descartarla).`, 0.5);
  }

  // 3. Semifinal con los ataques delante
  console.log("3/6 Semifinal…");
  const orden = barajar(finalistas);
  const nPodio = Math.min(3, orden.length);
  const semi = await elegir(`${CONTEXTO}

Eres el JUEZ de la semifinal. Cada finalista viene con el ataque de un fiscal. Un ataque fuerte resta,
pero una idea con un fallo que se arregla fácil puede seguir siendo la mejor.

${CRITERIOS}

FINALISTAS:
${orden.map((id) => `${ficha(POR_ID[id])}\n    FISCAL: ${informe.fiscal[id].replace(/\n+/g, " / ")}`).join("\n\n")}

Puntúa cada una en una línea: id | TOTAL x | por qué en una frase.
Al final, en una línea sola, las ${nPodio} mejores de mejor a peor:
ELEGIDAS: id, id, id`, "ELEGIDAS", orden, nPodio);
  informe.semifinal = semi.texto;
  const podio = semi.ids;

  // 4. Defensa y final
  for (const id of podio) {
    console.log(`4/6 Defensa de ${id}…`);
    informe.defensa[id] = await preguntar(`${CONTEXTO}

Eres el DEFENSOR de esta idea. Responde al fiscal punto por punto: admite lo que sea cierto y di cómo se
arregla con lo que ya hay en el juego; rebate lo que sea injusto. Sé concreto y breve.
${REGLA_INVENTOS} No defiendas como existente nada que no esté en <juego>: di qué habría que construir.

IDEA:
${ficha(POR_ID[id])}

ATAQUE DEL FISCAL:
${informe.fiscal[id]}`, 0.6);
  }
  console.log("4/6 Final…");
  const ordenFinal = barajar(podio);
  const fin = await elegir(`${CONTEXTO}

Eres el JUEZ FINAL. Tienes ${podio.length} ideas, cada una con su ataque y su defensa. Elige UNA:
la que más mejora el juego para los jugadores una vez arreglados sus fallos.

${CRITERIOS}

${ordenFinal.map((id) => `${ficha(POR_ID[id])}\n  FISCAL:\n${sangrar(informe.fiscal[id])}\n  DEFENSA:\n${sangrar(informe.defensa[id])}`).join("\n\n")}

Razona en 3-5 frases comparándolas y termina con una línea sola:
GANADORA: id`, "GANADORA", podio, 1);
  informe.final = fin.texto;
  const ganadora = POR_ID[fin.ids[0]];

  // 5. Mejora → ataque → mejora
  console.log(`5/6 Mejorando ${ganadora.id}…`);
  const pedirMejora = (base, criticas) => preguntar(`${CONTEXTO}

Eres el diseñador jefe. Convierte esta idea en una propuesta lista para pasar al equipo.
${REGLA_INVENTOS} Si puedes cambiar algo inventado por algo que ya existe (por ejemplo una criatura
inventada por el yermón, el cavador, el estelero o el tolmo), hazlo.
MEJORAR ES RECORTAR: arregla las críticas quitando cosas, no añadiendo capas. La propuesta final debe
ser MÁS sencilla que la idea de partida. Nada de jerga, monedas, fragmentos, nodos ni pantallas nuevas.
Frases cortas; cada apartado en 1-3 líneas.

IDEA:
${base}

CRÍTICAS QUE DEBES RESOLVER:
${criticas}

Escribe, sin markdown:
NOMBRE: un nombre propio para la propuesta (inventado, sin franquicias).
EN UNA FRASE: qué es.
CÓMO SE JUEGA: paso a paso lo que hace el jugador, qué decide, qué gana y qué arriesga.
CONECTA CON: qué sistemas existentes del juego usa y cómo (SOLO los que aparecen en <juego>).
HAY QUE CONSTRUIR: lo nuevo que necesita (sistemas, criaturas, pantallas, objetos) y si se puede apoyar
en algo que ya existe en vez de inventarlo.
NÚMEROS: cifras de partida (tiempos, distancias, precios, probabilidades...).
MULTIJUGADOR: qué pasa cuando hay otros jugadores.
CÓMO SE VE Y SE OYE: aspecto, sonido, frases de la IA de a bordo o de la radio.
FALLOS ARREGLADOS: cada crítica y cómo queda resuelta.
PRIMER PASO: lo mínimo que habría que construir para probarla.`, 0.7);
  const v1 = await pedirMejora(ficha(ganadora),
    `${informe.fiscal[ganadora.id]}\n\nLo que dijo su defensa:\n${informe.defensa[ganadora.id]}`);
  console.log("5/6 Fiscal contra la versión mejorada…");
  const ataque2 = await preguntar(`${CONTEXTO}

Eres el FISCAL. Esta propuesta ya fue mejorada una vez. Busca lo que SIGUE mal: agujeros, abusos en
multijugador, números que no cuadran, cosas aburridas, partes caras de hacer, todo lo que sobre o la
complique (¿qué se puede quitar sin perder la gracia?), y cualquier cosa que dé por
existente sin estar en <juego> (o que esté en "CONECTA CON" sin existir). Lista los 3-5 problemas
reales que queden, uno por línea, con cómo lo notaría el jugador.

PROPUESTA:
${v1}`, 0.5);
  console.log("5/6 Segunda mejora…");
  const v2 = await pedirMejora(v1, ataque2);

  // 6. Veredicto
  console.log("6/6 Veredicto…");
  const rivales = podio.filter((id) => id !== ganadora.id);
  const resto = finalistas.filter((id) => id !== ganadora.id && !rivales.includes(id));
  const veredicto = await preguntar(`${CONTEXTO}

Eres el JUEZ FINAL y debes justificar tu decisión ante el equipo.
${REGLA_INVENTOS}

GANADORA (idea original): ${ficha(ganadora)}
VERSIÓN MEJORADA:
${v2}

RIVALES DE LA FINAL (llegaron al podio con ella):
${rivales.map((id) => `${ficha(POR_ID[id])}\n  Lo que le criticó el fiscal: ${informe.fiscal[id].replace(/\n+/g, " / ")}`).join("\n\n")}

OTRAS FINALISTAS (cayeron en la semifinal):
${resto.map((id) => ficha(POR_ID[id])).join("\n")}

Explica, sin markdown y en 4 partes:
POR QUÉ ES LA MEJOR: sus puntos fuertes según DIVERSION, ENCAJE, ORIGINALIDAD, VIABILIDAD, DURACION y SIMPLICIDAD, con una nota de 1 a 10 en cada uno. ENCAJE solo cuenta lo que existe en <juego>.
FRENTE A LA FINAL: compárala con CADA rival de la final por su id (${rivales.join(", ")}) y di por qué perdió cada uno.
LO QUE HAY QUE CONSTRUIR: lo que la propuesta necesita y hoy no existe en el juego.
RIESGOS QUE QUEDAN: lo que habría que vigilar al construirla.`, 0.4);

  // ---------- informe ----------
  const raya = "=".repeat(70);
  const sec = (t) => `\n\n${raya}\n${t}\n${raya}\n\n`;
  let txt = `VEREDICTO DEL ÁRBITRO — "${PALABRA}"\n${raya}\n` +
    `${TODAS.length} ideas juzgadas · ${finalistas.length} finalistas · podio: ${podio.join(", ")}\n` +
    `Ganadora: [${ganadora.id}] ${ganadora.texto}\n`;
  txt += sec("LA IDEA GANADORA, MEJORADA") + v2;
  txt += sec("POR QUÉ ES LA MEJOR") + veredicto;
  txt += sec("CÓMO ERA AL PRINCIPIO") + ficha(ganadora) +
    `\n\nAtaque del fiscal:\n${sangrar(informe.fiscal[ganadora.id])}` +
    `\n\nDefensa:\n${sangrar(informe.defensa[ganadora.id])}` +
    `\n\nPrimera mejora:\n${sangrar(v1)}` +
    `\n\nSegundo ataque (a la primera mejora):\n${sangrar(ataque2)}`;
  txt += sec("LA FINAL") + informe.final + "\n\n" + podio.filter((id) => id !== ganadora.id)
    .map((id) => `${ficha(POR_ID[id])}\n  Fiscal:\n${sangrar(informe.fiscal[id])}\n  Defensa:\n${sangrar(informe.defensa[id])}`).join("\n\n");
  txt += sec("SEMIFINAL") + informe.semifinal;
  txt += sec("FINALISTAS Y SUS FISCALES") + finalistas.map((id) => `${ficha(POR_ID[id])}\n${sangrar(informe.fiscal[id])}`).join("\n\n");
  txt += sec("ELIMINATORIA POR GRUPOS") + informe.eliminatoria
    .map((e) => `## Grupo ${e.grupo.n}: ${e.grupo.titulo}\nPasan: ${e.ids.join(", ")}\n${sangrar(e.texto)}`).join("\n\n");
  fs.writeFileSync(path.join(SALIDA, "4_arbitro.txt"), txt + "\n", "utf8");
  console.log(`Hecho. Ganadora: [${ganadora.id}] ${ganadora.texto.slice(0, 90)}`);
  console.log(`Informe: ${path.join(SALIDA, "4_arbitro.txt")}`);
}

main().catch((e) => {
  console.error("Error:", e.message);
  if (/fetch failed|ECONNREFUSED/.test(e.message))
    console.error(`¿Está llama-server encendido en ${URL_LLAMA}? Cámbialo con --url o LLAMA_URL.`);
  process.exit(1);
});
