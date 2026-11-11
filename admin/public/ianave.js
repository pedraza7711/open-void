/*
 * Mando de eventos — pestaña IA de la nave.
 *
 * Enseña lo que publica el servidor (data/ia_nave/estado.json) y edita los
 * ajustes y las frases de cada momento. Usa $, $$, api y escapa de app.js.
 */
'use strict';

// `avisos`: el ultimo mensaje de cada momento, que sobrevive al repintado.
const ianave = { ultimo: null, configCargada: false, abiertos: new Set(), avisos: {} };

const ETAPAS = { 1: 'fría', 2: 'familiar', 3: 'veterana' };
const NIVEL_IA = { normal: 'habla normal', callada: 'callada', silenciada: 'silenciada' };


async function refrescaIA() {
  const r = await api('GET', '/api/ianave/estado');
  if (!r.ok) return;
  ianave.ultimo = r.datos;
  pintaIA(r.datos);
}


function pintaIA(d) {
  const est = d.estado;
  const luces = [
    [d.servidor ? 'bien' : 'mal', d.servidor ? 'Servidor del juego en marcha' : 'Servidor del juego apagado'],
    [d.f5 ? 'bien' : 'mal', d.f5 ? 'F5-TTS listo' : 'F5-TTS no contesta'],
    [d.config.encendida ? 'bien' : 'ojo', d.config.encendida ? 'IA encendida' : 'IA apagada'],
  ];
  $('#ia-luces').innerHTML = luces.map(([c, t]) => '<span class="luz ' + c + '">' + escapa(t) + '</span>').join('');
  const pg = est && est.pregrabado ? est.pregrabado : null;
  $('#ia-progreso').style.width = pg && pg.total ? (100 * pg.hechas / pg.total) + '%' : '0';
  $('#ia-pregrabado').textContent = pg
    ? 'Grabadas ' + pg.hechas + ' de ' + pg.total + ' frases fijas con la voz «' + d.config.voz + '».'
      + (pg.hechas < pg.total ? ' Se graban solas cuando F5 y la radio están libres.' : ' Todas listas: suenan al instante.')
    : 'El servidor del juego no está en marcha: no hay datos de grabación.';
  $('#contador-ianave').textContent = est && est.conectados ? String(est.conectados) : '';

  if (!ianave.configCargada) cargaConfigIA(d.config);
  pintaMomentos(d.momentos);
  pintaPilotos(est ? est.pilotos || [] : []);
}


// ---------------------------------------------------------------- ajustes

async function cargaConfigIA(cfg) {
  ianave.configCargada = true;
  $('#ia-encendida').checked = !!cfg.encendida;
  $('#ia-velocidad').value = cfg.velocidad;
  $('#ia-velocidad-v').textContent = '×' + Number(cfg.velocidad).toFixed(2);
  $('#ia-pausa').value = cfg.pausaSeg;
  $('#ia-calma').value = cfg.calmaMin;
  $('#ia-e2').value = cfg.etapa2Vuelos;
  $('#ia-e3v').value = cfg.etapa3Vuelos;
  $('#ia-e3e').value = cfg.etapa3Entregas;
  $('#ia-f5').value = cfg.f5Url;
  const r = await api('GET', '/api/radio/voces');
  const voces = r.ok ? r.datos.voces.map((v) => v.nombre) : [];
  if (!voces.includes(cfg.voz)) voces.unshift(cfg.voz);
  $('#ia-voz').innerHTML = voces.map((n) => '<option value="' + escapa(n) + '"' + (n === cfg.voz ? ' selected' : '') + '>'
    + escapa(n) + '</option>').join('');
}

$('#ia-velocidad').addEventListener('input', (e) => { $('#ia-velocidad-v').textContent = '×' + Number(e.target.value).toFixed(2); });

$('#ia-guardar').addEventListener('click', async () => {
  const r = await api('POST', '/api/ianave/config', {
    encendida: $('#ia-encendida').checked,
    voz: $('#ia-voz').value,
    velocidad: Number($('#ia-velocidad').value),
    pausaSeg: Number($('#ia-pausa').value),
    calmaMin: Number($('#ia-calma').value),
    etapa2Vuelos: Number($('#ia-e2').value),
    etapa3Vuelos: Number($('#ia-e3v').value),
    etapa3Entregas: Number($('#ia-e3e').value),
    f5Url: $('#ia-f5').value,
  });
  $('#ia-guardado').textContent = r.ok ? 'Guardado. El servidor lo aplica en su próxima frase.' : (r.datos.razon || 'Error');
  setTimeout(() => { $('#ia-guardado').textContent = ''; }, 5000);
  refrescaIA();
});

async function pruebaVozIA(texto, estado, audio) {
  estado.textContent = 'Generando con F5…';
  const r = await api('POST', '/api/ianave/prueba', { texto: texto, voz: $('#ia-voz').value, velocidad: Number($('#ia-velocidad').value) });
  if (!r.ok) { estado.textContent = r.datos.razon || 'Error'; return; }
  estado.textContent = 'Listo en ' + r.datos.segundos.toFixed(1) + ' s';
  audio.src = r.datos.audio;
  audio.hidden = false;
  audio.play().catch(() => {});
}

$('#ia-probar').addEventListener('click', () => pruebaVozIA($('#ia-prueba').value, $('#ia-prueba-estado'), $('#ia-prueba-audio')));


// ---------------------------------------------------------------- momentos

function sinMarca(l) { return String(l).replace(/^E[123]{1,3}\|\s*/, ''); }

function pintaMomentos(momentos) {
  const caja = $('#ia-momentos');
  // No se repinta lo que el admin esta editando: se perderia lo escrito.
  const firma = JSON.stringify(momentos.map((m) => [m.id, m.editado, m.activo, m.datos.length, m.remates.length]));
  if (caja.dataset.firma === firma && !caja.dataset.forzar) return;
  caja.dataset.firma = firma;
  delete caja.dataset.forzar;
  const grupos = {};
  for (const m of momentos) (grupos[m.grupo] = grupos[m.grupo] || []).push(m);
  caja.innerHTML = Object.entries(grupos).map(([g, lista]) => '<h3 class="radio-sub">' + escapa(g) + '</h3>'
    + lista.map((m) => htmlMomento(m)).join('')).join('');
  for (const m of momentos) enlazaMomento(m);
}

function htmlMomento(m) {
  const abierto = ianave.abiertos.has(m.id) ? ' open' : '';
  return '<details class="ia-momento' + (m.activo ? '' : ' apagado') + '" data-id="' + m.id + '"' + abierto + '>'
    + '<summary><span class="item-titulo">' + escapa(m.nombre) + '</span>'
    + (m.urgente ? ' <span class="etiqueta-ia urgente">aviso</span>' : '')
    + (m.editado ? ' <span class="etiqueta-ia">editado</span>' : '')
    + (m.activo ? '' : ' <span class="etiqueta-ia">apagado</span>')
    + ' <span class="item-meta">' + m.datos.length + ' datos · ' + m.remates.length + ' remates · habla '
    + Math.round(m.prob * 100) + ' %</span></summary>'
    + '<p class="item-meta">' + escapa(m.descripcion) + '</p>'
    + '<div class="rejilla">'
    + '<div class="campo"><label class="item-meta"><input type="checkbox" data-c="activo" style="width:auto"' + (m.activo ? ' checked' : '') + '> Activo</label></div>'
    + '<div class="campo"><label class="etiqueta">Habla <span data-v="prob">' + Math.round(m.prob * 100) + ' %</span></label>'
    + '<input type="range" min="0" max="1" step="0.05" data-c="prob" value="' + m.prob + '"></div>'
    + '<div class="campo"><label class="etiqueta">Con remate <span data-v="probRemate">' + Math.round(m.probRemate * 100) + ' %</span></label>'
    + '<input type="range" min="0" max="1" step="0.05" data-c="probRemate" value="' + m.probRemate + '"></div>'
    + '<div class="campo"><label class="etiqueta">No repetir antes de (s)</label>'
    + '<input type="number" min="0" step="5" data-c="esperaSeg" value="' + m.esperaSeg + '"></div>'
    + '</div>'
    + '<label class="etiqueta">Datos (' + m.datos.length + ')</label>'
    + '<textarea rows="' + Math.min(14, Math.max(3, m.datos.length + 1)) + '" data-c="datos">' + escapa(m.datos.join('\n')) + '</textarea>'
    + '<label class="etiqueta">Remates (' + m.remates.length + ')' + (m.remates.length ? '' : ' — este momento se dice sin remate') + '</label>'
    + '<textarea rows="' + Math.min(14, Math.max(2, m.remates.length + 1)) + '" data-c="remates">' + escapa(m.remates.join('\n')) + '</textarea>'
    + '<div class="botones">'
    + '<button class="boton primario" data-a="guarda">Guardar</button>'
    + '<button class="boton" data-a="oye">▶ Oír una al azar</button>'
    + (m.editado ? '<button class="boton" data-a="restaura">Restaurar de fábrica</button>' : '')
    + '<span class="item-meta" data-a="estado">' + escapa(ianave.avisos[m.id] || '') + '</span></div>'
    + '<audio controls hidden></audio>'
    + '</details>';
}

function enlazaMomento(m) {
  const el = $('.ia-momento[data-id="' + m.id + '"]');
  if (!el) return;
  el.addEventListener('toggle', () => { if (el.open) ianave.abiertos.add(m.id); else ianave.abiertos.delete(m.id); });
  for (const k of ['prob', 'probRemate']) {
    const r = $('[data-c="' + k + '"]', el);
    r.addEventListener('input', () => { $('[data-v="' + k + '"]', el).textContent = Math.round(r.value * 100) + ' %'; });
  }
  const estado = $('[data-a="estado"]', el);
  $('[data-a="guarda"]', el).addEventListener('click', async () => {
    const lineas = (k) => $('[data-c="' + k + '"]', el).value.split('\n').map((x) => x.trim()).filter(Boolean);
    const r = await api('POST', '/api/ianave/momento', {
      id: m.id,
      activo: $('[data-c="activo"]', el).checked,
      prob: Number($('[data-c="prob"]', el).value),
      probRemate: Number($('[data-c="probRemate"]', el).value),
      esperaSeg: Number($('[data-c="esperaSeg"]', el).value),
      datos: lineas('datos'),
      remates: lineas('remates'),
    });
    ianave.avisos[m.id] = r.ok ? 'Guardado. Las frases nuevas se graban solas en los ratos libres.' : (r.datos.razon || 'Error');
    estado.textContent = ianave.avisos[m.id];
    if (r.ok) { $('#ia-momentos').dataset.forzar = '1'; refrescaIA(); }
  });
  $('[data-a="oye"]', el).addEventListener('click', () => {
    const datos = $('[data-c="datos"]', el).value.split('\n').map((x) => x.trim()).filter(Boolean);
    const remates = $('[data-c="remates"]', el).value.split('\n').map((x) => x.trim()).filter(Boolean);
    if (!datos.length) return;
    let texto = sinMarca(datos[Math.floor(Math.random() * datos.length)]);
    if (remates.length && Math.random() < 0.7) texto += ' ' + sinMarca(remates[Math.floor(Math.random() * remates.length)]);
    texto = texto.replace(/\{(\w+)\}/g, (x, k) => (k === 'creditos' ? 'ciento cincuenta' : k === 'horas' ? 'doce' : 'tres'));
    pruebaVozIA(texto, estado, $('audio', el));
    estado.textContent = '«' + texto + '» — generando…';
  });
  const rest = $('[data-a="restaura"]', el);
  if (rest) rest.addEventListener('click', async () => {
    if (!confirm('¿Volver a las frases de fábrica de «' + m.nombre + '»? Se pierden tus cambios en este momento.')) return;
    const r = await api('POST', '/api/ianave/restaura', { id: m.id });
    if (r.ok) { ianave.avisos[m.id] = 'Restaurado.'; $('#ia-momentos').dataset.forzar = '1'; refrescaIA(); }
  });
}


// ---------------------------------------------------------------- capitanes

function pintaPilotos(lista) {
  const html = lista.length ? lista.map((p) => {
    const c = p.contadores || {};
    const ultimas = (p.ultimas || []).map((u) => '<div class="item-meta">' + escapa(hora(u.t)) + ' · ' + escapa(u.momento)
      + (u.voz ? '' : ' (sin voz)') + ' — «' + escapa(u.texto) + '»</div>').join('');
    return '<div class="item"><div class="item-cuerpo">'
      + '<div class="item-arriba"><span class="item-titulo">' + escapa(p.nombre || '(sin nombre)') + '</span>'
      + '<span class="etiqueta-ia">etapa ' + p.etapa + ' · ' + ETAPAS[p.etapa] + '</span>'
      + '<span class="item-meta">' + escapa(NIVEL_IA[p.nivel] || p.nivel) + '</span></div>'
      + '<div class="item-meta">' + c.vuelos + ' despegues · ' + c.entregas + ' entregas · ' + c.horas + ' h de vuelo · derribado '
      + c.derribado + ' · aterrizajes bruscos ' + c.bruscos + ' · cajas rotas ' + c.cajasRotas + ' · contratos fallidos '
      + c.fallidos + ' · criminal ' + c.criminal + '</div>'
      + (ultimas ? '<details><summary class="item-meta">Lo último que le ha dicho</summary>' + ultimas + '</details>' : '')
      + '</div></div>';
  }).join('') : '<p class="vacio">Aún no ha hablado con ningún capitán (o el servidor está apagado).</p>';
  if ($('#ia-pilotos').dataset.html !== html) {
    $('#ia-pilotos').dataset.html = html;
    $('#ia-pilotos').innerHTML = html;
  }
}


if (location.hash === '#ianave') {
  const p = document.querySelector('.pestana[data-vista="ianave"]');
  if (p) p.click();
}

refrescaIA();
setInterval(() => {
  if ($('#vista-ianave').classList.contains('activa')) refrescaIA();
}, 3000);
