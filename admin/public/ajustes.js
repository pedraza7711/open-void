/*
 * Mando de eventos — pestaña Ajustes del juego.
 *
 * Una ficha por ajuste (server/ajustes/*.js): deslizador, valor, explicacion y
 * "de fábrica". Se guarda al soltar el deslizador; el juego lo recibe en un
 * par de segundos. Son cientos: van por areas (botones de arriba) y por
 * grupos plegables, con buscador. Usa $, api y escapa de app.js.
 */
'use strict';

const NOMBRE_AREA = {
  vuelo: 'Vuelo', combate: 'Combate', mineria: 'Minería', economia: 'Economía', contratos: 'Contratos',
  eventos: 'Eventos', speeder: 'Speeder', a_pie: 'A pie', multijugador: 'Multijugador', mundo: 'Mundo',
  radio: 'Radio', sonido: 'Sonido', visual: 'Vista y ambiente',
};
const NOMBRE_LADO = { servidor: 'servidor', cliente: 'juego', ambos: 'servidor y juego' };

const ajustesUI = { lista: [], area: '', filtro: '', soloCambiados: false, abiertos: new Set(), firma: '' };


function numAjuste(a, v) {
  const decimales = String(a.paso).includes('.') ? String(a.paso).split('.')[1].length : 0;
  const n = Number(v).toFixed(Math.min(decimales, 4)).replace('.', ',');
  if (a.unidad === '×') return '×' + n;
  if (a.unidad === 'dB') return (Number(v) > 0 ? '+' : '') + n + ' dB';
  return n + (a.unidad ? ' ' + a.unidad : '');
}


// Cuanto es en "veces" un cambio en dB: la gente piensa en "el doble", no en dB.
function vecesDb(db) {
  const x = Math.pow(10, db / 20);
  if (Math.abs(db) < 0.05) return 'igual';
  return x >= 1 ? '≈ ×' + x.toFixed(2).replace('.', ',') + ' de amplitud' : '≈ ' + Math.round(x * 100) + ' % de amplitud';
}


async function refrescaAjustes() {
  const r = await api('GET', '/api/ajustes');
  if (!r.ok) return;
  ajustesUI.lista = r.datos.ajustes;
  pintaAreas();
  pintaAjustes();
}


function pintaAreas() {
  const cuenta = {};
  const cambiados = {};
  for (const a of ajustesUI.lista) {
    cuenta[a.area] = (cuenta[a.area] || 0) + 1;
    if (a.editado) cambiados[a.area] = (cambiados[a.area] || 0) + 1;
  }
  const areas = Object.keys(cuenta);
  const total = ajustesUI.lista.length;
  const nCambiados = ajustesUI.lista.filter((a) => a.editado).length;
  $('#contador-ajustes').textContent = String(nCambiados || '');
  const boton = (id, texto, n, c) => '<button class="chip-area' + (ajustesUI.area === id ? ' activa' : '') + '" data-area="' + escapa(id) + '">'
    + escapa(texto) + ' <span class="item-meta">' + n + '</span>' + (c ? ' <span class="etiqueta-ia">' + c + ' cambiados</span>' : '') + '</button>';
  $('#ajustes-areas').innerHTML = boton('', 'Todo', total, nCambiados)
    + areas.map((ar) => boton(ar, NOMBRE_AREA[ar] || ar, cuenta[ar], cambiados[ar])).join('');
  for (const b of document.querySelectorAll('#ajustes-areas .chip-area')) {
    b.addEventListener('click', () => { ajustesUI.area = b.dataset.area; pintaAreas(); pintaAjustes(); });
  }
}


function visibles() {
  const filtro = ajustesUI.filtro.trim().toLowerCase();
  return ajustesUI.lista.filter((a) => (!ajustesUI.area || a.area === ajustesUI.area)
    && (!ajustesUI.soloCambiados || a.editado)
    && (!filtro || (a.nombre + ' ' + a.explica + ' ' + a.grupo + ' ' + a.id).toLowerCase().includes(filtro)));
}


function pintaAjustes() {
  const caja = $('#ajustes-lista');
  const lista = visibles();
  const buscando = !!ajustesUI.filtro.trim() || ajustesUI.soloCambiados;
  const grupos = {};
  for (const a of lista) (grupos[a.grupo] = grupos[a.grupo] || []).push(a);
  $('#ajustes-resumen').textContent = lista.length + ' ajustes en ' + Object.keys(grupos).length + ' grupos';
  caja.innerHTML = Object.keys(grupos).length
    ? Object.entries(grupos).map(([g, as]) => {
      const abierto = buscando || ajustesUI.abiertos.has(g) ? ' open' : '';
      const nCamb = as.filter((a) => a.editado).length;
      return '<details class="ajustes-grupo" data-grupo="' + escapa(g) + '"' + abierto + '>'
        + '<summary><span class="item-titulo">' + escapa(g) + '</span> <span class="item-meta">' + as.length + ' ajustes</span>'
        + (nCamb ? ' <span class="etiqueta-ia">' + nCamb + ' cambiados</span>' : '') + '</summary>'
        + as.map(htmlAjuste).join('') + '</details>';
    }).join('')
    : '<p class="vacio">Ningún ajuste coincide.</p>';
  for (const d of caja.querySelectorAll('details.ajustes-grupo')) {
    d.addEventListener('toggle', () => {
      if (d.open) ajustesUI.abiertos.add(d.dataset.grupo); else ajustesUI.abiertos.delete(d.dataset.grupo);
    });
  }
  for (const a of lista) enlazaAjuste(a);
}


function htmlAjuste(a) {
  const control = a.tipo === 'si_no'
    ? '<label class="item-meta"><input type="checkbox" data-c="valor" style="width:auto"' + (a.valor ? ' checked' : '') + '> Activado</label>'
    : '<input type="range" data-c="valor" min="' + a.min + '" max="' + a.max + '" step="' + a.paso + '" value="' + a.valor + '">';
  const fabrica = a.tipo === 'si_no' ? (a.defecto ? 'activado' : 'desactivado') : numAjuste(a, a.defecto);
  return '<div class="ajuste' + (a.editado ? ' editado' : '') + '" data-id="' + escapa(a.id) + '">'
    + '<div class="ajuste-arriba"><span class="item-titulo">' + escapa(a.nombre) + '</span>'
    + (a.editado ? ' <span class="etiqueta-ia">cambiado</span>' : '')
    + '<span class="ajuste-valor" data-v="valor">' + (a.tipo === 'si_no' ? '' : escapa(numAjuste(a, a.valor))) + '</span></div>'
    + '<div class="ajuste-control">' + control + '</div>'
    + '<p class="item-texto">' + escapa(a.explica) + '</p>'
    + '<div class="ajuste-pie item-meta">'
    + '<span>De fábrica: ' + escapa(fabrica) + (a.tipo !== 'si_no' ? ' · rango ' + escapa(numAjuste(a, a.min)) + ' a ' + escapa(numAjuste(a, a.max)) : '') + '</span>'
    + (a.unidad === 'dB' ? '<span data-v="veces">' + escapa(vecesDb(a.valor)) + '</span>' : '')
    + '<span class="ajuste-id" title="Nombre en el código y quién lo usa">' + escapa(a.id) + ' · ' + escapa(NOMBRE_LADO[a.lado] || a.lado) + '</span>'
    + (a.editado ? '<button class="boton pequeno" data-a="restaura">Volver al de fábrica</button>' : '')
    + '<span data-a="estado"></span>'
    + '</div></div>';
}


function enlazaAjuste(a) {
  const el = $('.ajuste[data-id="' + a.id + '"]');
  if (!el) return;
  const control = $('[data-c="valor"]', el);
  const guarda = async (cuerpo) => {
    const estado = $('[data-a="estado"]', el);
    estado.textContent = 'Guardando…';
    const r = await api('POST', '/api/ajustes', Object.assign({ id: a.id }, cuerpo));
    if (!r.ok) { estado.textContent = r.datos.razon || 'Error'; return; }
    ajustesUI.lista = r.datos.ajustes;
    pintaAreas();
    pintaAjustes();
    const nuevo = $('.ajuste[data-id="' + a.id + '"] [data-a="estado"]');
    if (nuevo) {
      nuevo.textContent = 'Guardado: el juego lo aplica en un par de segundos.';
      setTimeout(() => { nuevo.textContent = ''; }, 4000);
    }
  };
  if (a.tipo === 'si_no') {
    control.addEventListener('change', () => guarda({ valor: control.checked }));
  } else {
    control.addEventListener('input', () => {
      $('[data-v="valor"]', el).textContent = numAjuste(a, control.value);
      const veces = $('[data-v="veces"]', el);
      if (veces) veces.textContent = vecesDb(Number(control.value));
    });
    // Al soltar, no en cada paso del deslizador.
    control.addEventListener('change', () => guarda({ valor: Number(control.value) }));
  }
  const rest = $('[data-a="restaura"]', el);
  if (rest) rest.addEventListener('click', () => guarda({ restaura: true }));
}


$('#ajustes-buscar').addEventListener('input', (e) => {
  ajustesUI.filtro = e.target.value;
  pintaAjustes();
});
$('#ajustes-cambiados').addEventListener('change', (e) => {
  ajustesUI.soloCambiados = e.target.checked;
  pintaAjustes();
});

if (location.hash === '#ajustes') {
  const p = document.querySelector('.pestana[data-vista="ajustes"]');
  if (p) p.click();
}

refrescaAjustes();
