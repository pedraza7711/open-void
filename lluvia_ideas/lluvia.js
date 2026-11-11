#!/usr/bin/env node
// Lluvia de ideas en 3 niveles para Open Void con un modelo local (Gemma 4 en llama-server).
//
//   node lluvia.js fauna
//   node lluvia.js "clima extremo" --url http://127.0.0.1:8080 --por-subidea 1
//
// Salida en lluvia_ideas/salidas/<palabra>/:
//   1_ideas.txt          10 ideas principales
//   2_subideas.txt       10 subideas por idea (100)
//   3_ideas_finales.txt  N ideas concretas por subidea (por defecto 1 → 100)
//
// Hace una llamada para el nivel 1, una por idea para el nivel 2 y una por idea para el nivel 3,
// así cada respuesta es corta y el modelo no se corta ni se le acaba el contexto.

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
const POR_SUBIDEA = Math.max(1, parseInt(opcion("--por-subidea", "1"), 10) || 1);
const TEMPERATURA = parseFloat(opcion("--temp", "0.9"));
const MAX_TOKENS = parseInt(opcion("--max-tokens", "6000"), 10);
const PALABRA = args.join(" ").trim();

if (!PALABRA) {
  console.log('Uso: node lluvia.js <palabra> [--url http://127.0.0.1:8080] [--por-subidea 1] [--temp 0.9]');
  process.exit(1);
}

const JUEGO = fs.readFileSync(path.join(__dirname, "juego.md"), "utf8");
const carpetaNombre = PALABRA.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
  .replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, "") || "palabra";
const SALIDA = path.join(__dirname, "salidas", carpetaNombre);
fs.mkdirSync(SALIDA, { recursive: true });

// ---------- texto común ----------
const REGLAS = `Eres el diseñador jefe de este videojuego:

<juego>
${JUEGO}
</juego>

Estás haciendo una lluvia de ideas organizada sobre la palabra "${PALABRA}".
REGLAS:
- Todo debe encajar en ESTE juego: apóyate en lo que ya existe y di con qué se conecta.
- No propongas lo que ya existe tal cual ni lo descartado; sí puedes ampliarlo.
- Nada de nombres ni estética de franquicias existentes; inventa nombres propios.
- Ideas jugables: qué hace el jugador, por qué le importa, qué gana o arriesga.
- En español. Sin introducción ni despedida, sin markdown: solo la lista pedida.

SIMPLES Y PRÁCTICAS (lo más importante):
- Cada idea se entiende a la primera, como se la contarías a un amigo: "los yermones huyen si aterrizas
  cerca y dejan pisadas que el speeder puede seguir".
- Usa una o dos cosas que ya existen; nada de sistemas nuevos, monedas, fragmentos, nodos, ciclos,
  redes, índices ni pantallas nuevas.
- Lo que el jugador VE y HACE, no teoría. Sin palabras rimbombantes ni nombres misteriosos.
- Pequeña: se podría hacer en pocos días. Mejor una cosa pequeña que se nota que una grande que nunca llega.`;

// ---------- llamada al modelo ----------
async function preguntar(prompt) {
  const r = await fetch(URL_LLAMA + "/v1/chat/completions", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      messages: [{ role: "user", content: prompt }],
      temperature: TEMPERATURA,
      top_p: 0.95,
      max_tokens: MAX_TOKENS,
      stream: false,
    }),
  });
  if (!r.ok) throw new Error(`llama-server respondió ${r.status}: ${await r.text()}`);
  const j = await r.json();
  let texto = j.choices?.[0]?.message?.content || "";
  // Por si el modelo piensa en voz alta dentro del contenido.
  texto = texto.replace(/<think>[\s\S]*?<\/think>/gi, "")
    .replace(/<\|channel\|?>thought[\s\S]*?<channel\|>/gi, "");
  return texto.trim();
}

// Saca las líneas numeradas "1. Algo", "3) Algo", "- 4. Algo", "**5.** Algo".
function lineasNumeradas(texto) {
  const out = [];
  for (let l of texto.split(/\r?\n/)) {
    l = l.replace(/\*\*/g, "").replace(/^[\s\-•#]+/, "");
    const m = l.match(/^(\d+)(?:\.\d+)*[.)]?\s+(.+)$/);
    if (m && m[2].trim().length > 3) out.push(m[2].trim());
  }
  return out;
}

// Pregunta hasta conseguir al menos `n` elementos (3 intentos).
async function lista(prompt, n, etiqueta) {
  let mejor = [];
  for (let intento = 1; intento <= 3; intento++) {
    const items = lineasNumeradas(await preguntar(prompt));
    if (items.length > mejor.length) mejor = items;
    if (mejor.length >= n) return mejor.slice(0, n);
    console.log(`  ${etiqueta}: salieron ${items.length} de ${n}, repito (${intento}/3)…`);
  }
  console.log(`  ${etiqueta}: me quedo con ${mejor.length}.`);
  return mejor;
}

function guardar(nombre, texto) {
  fs.writeFileSync(path.join(SALIDA, nombre), texto, "utf8");
}

// ---------- los tres niveles ----------
async function main() {
  console.log(`Lluvia de ideas: "${PALABRA}" → ${SALIDA}`);
  const cabecera = (t) => `${t} — "${PALABRA}"\n${"=".repeat(60)}\n\n`;

  // NIVEL 1
  console.log("Nivel 1: 10 ideas principales…");
  const ideas = await lista(`${REGLAS}

TAREA: escribe 10 ideas principales sobre "${PALABRA}", muy distintas entre sí (mecánica, economía,
exploración, combate, ambiente, multijugador, narrativa, sonido...).
Formato, una por línea, numeradas del 1 al 10:
1. Título corto — qué pasa y qué hace el jugador, en 1-2 frases sencillas. [Usa: lo que ya existe]`, 10, "nivel 1");
  guardar("1_ideas.txt", cabecera("IDEAS PRINCIPALES") + ideas.map((t, i) => `${i + 1}. ${t}`).join("\n\n") + "\n");

  // NIVEL 2
  const subideas = [];
  let txt2 = cabecera("SUBIDEAS (10 por idea)");
  for (let i = 0; i < ideas.length; i++) {
    console.log(`Nivel 2: subideas de la idea ${i + 1}/${ideas.length}…`);
    const subs = await lista(`${REGLAS}

Ideas principales ya elegidas (para no repetirte entre ellas):
${ideas.map((t, k) => `${k + 1}. ${t}`).join("\n")}

TAREA: escribe 10 subideas de la idea ${i + 1}: maneras pequeñas y distintas de llevarla al juego
(una variante, un detalle que se ve u oye, una recompensa, un peligro, algo con otros jugadores...).
No la compliques: cada subidea es UNA cosa sencilla, no un sistema.
Formato, una por línea, numeradas del 1 al 10:
1. Título corto — una frase sencilla.`, 10, `idea ${i + 1}`);
    subideas.push(subs);
    txt2 += `## Idea ${i + 1}: ${ideas[i]}\n` + subs.map((s, k) => `  ${i + 1}.${k + 1}. ${s}`).join("\n") + "\n\n";
    guardar("2_subideas.txt", txt2);
  }

  // NIVEL 3
  let txt3 = cabecera(`IDEAS FINALES (${POR_SUBIDEA} por subidea)`);
  let total = 0;
  for (let i = 0; i < ideas.length; i++) {
    const subs = subideas[i];
    if (!subs.length) continue;
    const n = subs.length * POR_SUBIDEA;
    console.log(`Nivel 3: ideas concretas de la idea ${i + 1}/${ideas.length} (${n})…`);
    const finales = await lista(`${REGLAS}

Idea principal: ${ideas[i]}
Sus subideas:
${subs.map((s, k) => `${k + 1}. ${s}`).join("\n")}

TAREA: para CADA subidea, en orden, escribe ${POR_SUBIDEA} idea(s) concreta(s) y fácil(es) de hacer:
exactamente qué se ve, qué pulsa el jugador y qué pasa, con un número si hace falta
(ej.: "si el speeder pasa a menos de 30 m de un yermón, la manada sale corriendo y suelta 1-3 pelos
que se venden en la tienda del pueblo"). Nada genérico y nada que necesite un sistema nuevo.
Escribe ${n} líneas numeradas del 1 al ${n}${POR_SUBIDEA > 1 ? ` (las ${POR_SUBIDEA} primeras son de la subidea 1, las siguientes de la 2, etc.)` : " (la línea k es de la subidea k)"}:
1. idea concreta en una o dos frases.`, n, `idea ${i + 1} nivel 3`);
    txt3 += `## Idea ${i + 1}: ${ideas[i]}\n`;
    finales.forEach((f, k) => {
      const s = Math.floor(k / POR_SUBIDEA);
      const titulo = (subs[s] || "").split(" — ")[0];
      txt3 += `  ${i + 1}.${s + 1}.${(k % POR_SUBIDEA) + 1} (${titulo}) ${f}\n`;
    });
    txt3 += "\n";
    total += finales.length;
    guardar("3_ideas_finales.txt", txt3);
  }

  console.log(`Hecho: ${ideas.length} ideas, ${subideas.flat().length} subideas, ${total} ideas finales.`);
  console.log(`Carpeta: ${SALIDA}`);
}

main().catch((e) => {
  console.error("Error:", e.message);
  if (/fetch failed|ECONNREFUSED/.test(e.message))
    console.error(`¿Está llama-server encendido en ${URL_LLAMA}? Cámbialo con --url o LLAMA_URL.`);
  process.exit(1);
});
