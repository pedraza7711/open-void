/*
 * Mando de eventos — Ajustes del juego, apartado Tablas.
 *
 * Las tablas de server/ajustes_tablas.js (naves, armas, precios...) como
 * rejillas de numeros. Cada celda se guarda al confirmarla (Intro o al salir).
 * Si una tabla tiene mas columnas que filas se enseña girada, para que quepa.
 * Usa $, api y escapa de app.js.
 */
'use strict';

const tablasUI = { tablas: [], actual: '' };


function numTabla(v) {
  const n = Number(v);
  return Number.isInteger(n) ? String(n) : String(Math.round(n * 10000) / 10000);
}


async function refrescaTablas() {
  const r = await api('GET', '/api/tablas');
  if (!r.ok) { $('#tabla-vista').innerHTML = '<p class="vacio">No se pudieron leer las tablas.</p>'; return; }
  tablasUI.tablas = r.datos.tablas;
  if (!tablasUI.actual && tablasUI.tablas.length) tablasUI.actual = tablasUI.tablas[0].id;
  pintaListaTablas();
  pintaTabla();
}


function pintaListaTablas() {
  const porArea = {};
  for (const t of tablasUI.tablas) (porArea[t.area] = porArea[t.area] || []).push(t);
  $('#tablas-lista').innerHTML = Object.entries(porArea).map(([area, ts]) => '<span class="item-meta tablas-area">' + escapa(area) + ':</span>'
    + ts.map((t) => '<button class="chip-area' + (t.id === tablasUI.actual ? ' activa' : '') + '" data-tabla="' + escapa(t.id) + '">'
      + escapa(t.nombre) + (t.cambiados ? ' <span class="etiqueta-ia">' + t.cambiados + '</span>' : '') + '</button>').join('')).join('');
  for (const b of document.querySelectorAll('#tablas-lista .chip-area')) {
    b.addEventListener('click', () => { tablasUI.actual = b.dataset.tabla; pintaListaTablas(); pintaTabla(); });
  }
}


function pintaTabla() {
  const t = tablasUI.tablas.find((x) => x.id === tablasUI.actual);
  const caja = $('#tabla-vista');
  if (!t) { caja.innerHTML = ''; return; }
  const girada = t.columnas.length > t.filas.length;
  const celda = (f, col) => {
    const c = f.celdas[col.campo];
    if (!c) return '<td class="vacia">—</td>';
    return '<td class="' + (c.editado ? 'editada' : '') + '" title="De fábrica: ' + escapa(numTabla(c.fabrica)) + '">'
      + '<input type="number" step="any" data-ruta="' + escapa(c.ruta) + '" value="' + escapa(numTabla(c.valor)) + '">'
      + (c.editado ? '<button class="icono restaura" data-ruta="' + escapa(c.ruta) + '" title="Volver al de fábrica (' + escapa(numTabla(c.fabrica)) + ')">↺</button>' : '')
      + '</td>';
  };
  const cabCol = (col) => escapa(col.nombre) + (col.unidad ? ' <span class="item-meta">(' + escapa(col.unidad) + ')</span>' : '');
  let html = '<h3 class="radio-sub">' + escapa(t.nombre) + '</h3><p class="item-texto">' + escapa(t.explica) + '</p>'
    + '<div class="tabla-scroll"><table class="tabla-ajustes"><thead><tr><th></th>';
  if (girada) {
    html += t.filas.map((f) => '<th>' + escapa(f.nombre) + '</th>').join('') + '</tr></thead><tbody>';
    html += t.columnas.map((col) => '<tr><th>' + cabCol(col) + '</th>' + t.filas.map((f) => celda(f, col)).join('') + '</tr>').join('');
  } else {
    html += t.columnas.map((col) => '<th>' + cabCol(col) + '</th>').join('') + '</tr></thead><tbody>';
    html += t.filas.map((f) => '<tr><th>' + escapa(f.nombre) + '</th>' + t.columnas.map((col) => celda(f, col)).join('') + '</tr>').join('');
  }
  html += '</tbody></table></div><p class="item-meta" id="tabla-estado"></p>';
  caja.innerHTML = html;

  const guarda = async (cuerpo) => {
    $('#tabla-estado').textContent = 'Guardando…';
    const r = await api('POST', '/api/tablas', Object.assign({ tabla: t.id }, cuerpo));
    if (!r.ok) { $('#tabla-estado').textContent = r.datos.razon || 'Error'; return; }
    tablasUI.tablas = r.datos.tablas;
    pintaListaTablas();
    pintaTabla();
    $('#tabla-estado').textContent = 'Guardado: el servidor lo aplica en un par de segundos.';
  };
  for (const inp of caja.querySelectorAll('input[data-ruta]')) {
    inp.addEventListener('change', () => {
      if (inp.value === '' || !isFinite(Number(inp.value))) return;
      guarda({ ruta: inp.dataset.ruta, valor: Number(inp.value) });
    });
    inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') inp.blur(); });
  }
  for (const b of caja.querySelectorAll('button.restaura')) {
    b.addEventListener('click', () => guarda({ ruta: b.dataset.ruta, restaura: true }));
  }
}


for (const b of document.querySelectorAll('.ajustes-modo .chip-area')) {
  b.addEventListener('click', () => {
    for (const x of document.querySelectorAll('.ajustes-modo .chip-area')) x.classList.toggle('activa', x === b);
    const tablas = b.dataset.modo === 'tablas';
    $('#ajustes-sueltos').hidden = tablas;
    $('#ajustes-tablas').hidden = !tablas;
    if (tablas) refrescaTablas();
  });
}
