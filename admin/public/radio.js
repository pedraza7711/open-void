/*
 * Mando de eventos — pestaña Radio.
 *
 * La radio la programa el servidor del juego; aqui se enseña lo que
 * publica (data/radio/estado.json, via /api/radio/estado) y se le cambian
 * los ajustes, la musica y los comunicados. Usa $, $$, api y escapa de
 * app.js.
 */
'use strict';

const radio = { ultimo: null, configCargada: false, voces: null, subiendo: 0, arrastre: null };

function mmss(ms) {
  const s = Math.max(0, Math.round((ms || 0) / 1000));
  return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
}

const ICONO_CLASE = { noticia: '🚨', aviso: '📢', cierre: '📰', recordatorio: '🔁', relleno: '🎙', suceso: '👤', dedicatoria: '💌', boletin: '📈' };
const NOMBRE_CLASE = { noticia: 'Última hora', aviso: 'Comunicado', cierre: 'Cierre de evento', recordatorio: 'Recordatorio', relleno: 'Locutor',
  suceso: 'Suceso de pilotos', dedicatoria: 'Dedicatoria', boletin: 'Boletín del mercado' };


async function refrescaRadio() {
  const r = await api('GET', '/api/radio/estado');
  if (!r.ok) return;
  radio.ultimo = r.datos;
  pintaRadio(r.datos);
}


function pintaRadio(d) {
  const em = d.emision;
  const cfg = d.config;
  const luces = [
    d.servidor ? ['bien', 'Servidor emitiendo'] : ['mal', 'Servidor del juego apagado'],
    d.f5 ? ['bien', 'F5-TTS listo'] : ['mal', 'F5-TTS apagado: solo música'],
  ];
  if (em && em.locutor && em.locutor.enCola) luces.push(['ojo', 'Locutor preparando ' + em.locutor.enCola]);
  const pg = em && em.pregrabado;
  if (pg && pg.total) {
    luces.push(pg.hechas < pg.total
      ? ['ojo', 'Frases grabadas: ' + pg.hechas + ' de ' + pg.total + (d.f5 ? '' : ' (sigue cuando F5 vuelva)')]
      : ['bien', 'Las ' + pg.total + ' frases fijas, grabadas']);
  }
  if (!cfg.encendida) luces.push(['ojo', 'Emisora apagada']);
  $('#radio-luces').innerHTML = luces.map(([c, t]) => '<span class="luz ' + c + '">' + escapa(t) + '</span>').join('');
  $('#contador-radio').textContent = cfg.encendida && d.servidor ? 'ON' : '';
  $('#radio-encender').textContent = cfg.encendida ? 'Apagar emisora' : 'Encender emisora';

  // Lo que suena.
  const a = em && em.actual;
  const icono = $('#radio-icono');
  icono.className = 'radio-icono' + (a ? ' ' + a.tipo : '');
  if (!d.servidor) {
    icono.textContent = '📴';
    $('#radio-titulo').textContent = 'Sin emisión';
    $('#radio-texto').textContent = 'Arranca el servidor del juego: la radio vive allí.';
  } else if (!a) {
    icono.textContent = '📴';
    $('#radio-titulo').textContent = cfg.encendida ? 'Arrancando…' : 'Emisora apagada';
    $('#radio-texto').textContent = '';
  } else if (a.tipo === 'musica') {
    icono.textContent = '♪';
    $('#radio-titulo').textContent = a.titulo + (a.artista ? ' — ' + a.artista : '');
    $('#radio-texto').textContent = '';
  } else if (a.tipo === 'voz') {
    icono.textContent = ICONO_CLASE[a.clase] || '🎙';
    $('#radio-titulo').textContent = NOMBRE_CLASE[a.clase] || 'Locutor';
    $('#radio-texto').textContent = a.texto;
  } else if (a.tipo === 'cortinilla') {
    icono.textContent = '🔔';
    $('#radio-titulo').textContent = 'Cortinilla: ' + a.titulo;
    $('#radio-texto').textContent = '';
  } else {
    icono.textContent = '…';
    $('#radio-titulo').textContent = 'Silencio';
    $('#radio-texto').textContent = 'No hay música en la biblioteca: sube algunos temas.';
  }
  const pos = a ? Math.min(a.duracion, Date.now() - a.inicio) : 0;
  $('#radio-progreso').style.width = a && a.duracion ? (100 * pos / a.duracion) + '%' : '0';
  $('#radio-pos').textContent = a ? mmss(pos) : '';
  $('#radio-dur').textContent = a ? mmss(a.duracion) : '';

  const sig = [];
  if (em && em.urgentes && em.urgentes.length) sig.push('Preparando: ' + em.urgentes.map((u) => NOMBRE_CLASE[u.clase]).join(', '));
  if (em && em.charla) sig.push('Al acabar el tema: ' + (NOMBRE_CLASE[em.charla.clase] || 'locutor').toLowerCase()
    + ' — «' + em.charla.texto.slice(0, 110) + (em.charla.texto.length > 110 ? '…' : '') + '»');
  if (em && em.sucesos && em.sucesos.length) sig.push('Por contar: ' + em.sucesos.map((x) => x.tipo).join(', '));
  if (em && em.siguienteTema) sig.push('Siguiente tema: ' + em.siguienteTema);
  $('#radio-siguiente').textContent = sig.join(' · ');

  $('#radio-historial').innerHTML = em && em.historial && em.historial.length
    ? em.historial.slice(0, 15).map((h) => '<div class="item"><div class="item-cuerpo"><div class="item-meta">'
      + escapa(new Date(h.t).toLocaleTimeString('es', { hour: '2-digit', minute: '2-digit' })) + ' · '
      + escapa(h.tipo === 'voz' ? (NOMBRE_CLASE[h.clase] || 'Locutor') : h.tipo) + '</div><div class="item-texto">'
      + escapa(h.tipo === 'voz' ? h.texto : (h.titulo || '—')) + '</div></div></div>').join('')
    : '<p class="vacio">Todavía nada.</p>';

  pintaBiblioteca(d, a);
  if (!radio.configCargada) cargaConfig(cfg);
}


function filaTema(t, carpeta, sonando, n) {
  const activo = carpeta === 'cortinillas' || t.activo;
  return '<div class="tema' + (activo ? '' : ' apagado') + (sonando ? ' sonando' : '') + '" data-archivo="' + escapa(t.archivo) + '">'
    + (carpeta === 'musica' ? '<span class="asa" title="Arrastra para cambiar el orden">⠿</span>'
      + '<span class="posicion">' + n + '</span>' : '')
    + '<button class="icono escuchar" data-escuchar="' + escapa(carpeta + '/' + t.archivo) + '" title="Escuchar aquí">▶</button>'
    + '<div class="item-cuerpo"><div class="item-titulo">' + (sonando ? '♪ ' : '') + escapa(t.titulo || t.archivo)
    + (t.artista ? ' <span class="item-meta">— ' + escapa(t.artista) + '</span>' : '') + '</div>'
    + '<div class="item-meta">' + (t.duracion ? mmss(t.duracion) : 'midiendo…')
    + (t.veces ? ' · ' + t.veces + (t.veces === 1 ? ' vez' : ' veces') + ' hoy' : '')
    + (t.archivo !== t.titulo ? ' · ' + escapa(t.archivo) : '') + '</div></div>'
    + (carpeta === 'musica' ? '<label class="item-meta" title="Si está apagado, no suena en la radio">'
      + '<input type="checkbox" data-activa="' + escapa(t.archivo) + '"' + (activo ? ' checked' : '') + '> en antena</label>' : '')
    + '<button class="icono" data-borra="' + escapa(t.archivo) + '" data-carpeta="' + carpeta + '" title="Borrar">✕</button>'
    + '</div>';
}


// Mismo criterio que server/radio/biblioteca.js: primero el orden del
// admin, luego lo recien subido por titulo.
function ordenaTemas(temas, orden) {
  const pos = new Map((orden || []).map((a, i) => [a, i]));
  return temas.slice().sort((x, y) => {
    const px = pos.has(x.archivo) ? pos.get(x.archivo) : Infinity;
    const py = pos.has(y.archivo) ? pos.get(y.archivo) : Infinity;
    if (px !== py) return px < py ? -1 : 1;
    return String(x.titulo).localeCompare(String(y.titulo));
  });
}


function pintaBiblioteca(d, a) {
  const temas = ordenaTemas(d.biblioteca || [], d.config.orden);
  $('#radio-aleatorio').checked = !!d.config.aleatorio;
  $('#radio-orden-nota').textContent = temas.length < 2 ? ''
    : d.config.aleatorio ? 'El orden de la lista no cuenta mientras se mezcla.'
      : 'Suenan en este orden. Arrastra ⠿ para cambiarlo.';
  const activos = temas.filter((t) => t.activo).length;
  const total = temas.reduce((s, t) => s + (t.activo ? t.duracion || 0 : 0), 0);
  $('#radio-cuenta').textContent = temas.length ? '· ' + activos + ' en antena, ' + Math.round(total / 60000) + ' min de música' : '';
  const sonando = a && a.tipo === 'musica' ? a.archivo.replace(/^musica\//, '') : '';
  const html = temas.map((t, i) => filaTema(t, 'musica', t.archivo === sonando, i + 1)).join('');
  // Con un tema cogido no se repinta: se lo quitaria de la mano.
  if (!radio.arrastre && $('#radio-temas').dataset.html !== html) {
    $('#radio-temas').dataset.html = html;
    $('#radio-temas').innerHTML = html || '<p class="vacio">No hay música. Sin temas, la radio emite silencios entre locuciones.</p>';
  }
  const cort = (d.cortinillas || []).map((t) => filaTema(t, 'cortinillas', false)).join('');
  if ($('#radio-cortinillas').dataset.html !== cort) {
    $('#radio-cortinillas').dataset.html = cort;
    $('#radio-cortinillas').innerHTML = cort || '<p class="vacio">Sin cortinillas: las noticias entran directamente con la voz.</p>';
  }
}


// ---------------------------------------------------------------- ajustes

async function cargaConfig(cfg) {
  radio.configCargada = true;
  $('#radio-emisora').value = cfg.emisora;
  $('#radio-velocidad').value = cfg.velocidad;
  $('#radio-velocidad-v').textContent = '×' + Number(cfg.velocidad).toFixed(2);
  $('#radio-recordatorio').value = cfg.recordatorioMin;
  $('#radio-relleno').value = cfg.relleno;
  $('#radio-relleno-v').textContent = Math.round(cfg.relleno * 100) + ' %';
  $('#radio-f5').value = cfg.f5Url;
  $('#radio-boletin').value = cfg.boletinMin;
  $('#radio-sucesos').checked = cfg.sucesos !== false;
  $('#radio-dedicatorias').checked = cfg.dedicatorias !== false;
  await cargaVoces(cfg.voz);
}


async function cargaVoces(elegida) {
  const sel = $('#radio-voz');
  const r = await api('GET', '/api/radio/voces');
  const voces = r.ok ? r.datos.voces : [];
  const nombres = voces.map((v) => v.nombre);
  if (elegida && !nombres.includes(elegida)) nombres.unshift(elegida);
  sel.innerHTML = nombres.map((n) => {
    const v = voces.find((x) => x.nombre === n);
    const nota = v && !v.transcripcion ? ' (sin transcripción: lenta)' : '';
    return '<option value="' + escapa(n) + '"' + (n === elegida ? ' selected' : '') + '>' + escapa(n + nota) + '</option>';
  }).join('');
}

$('#radio-velocidad').addEventListener('input', (e) => { $('#radio-velocidad-v').textContent = '×' + Number(e.target.value).toFixed(2); });
$('#radio-relleno').addEventListener('input', (e) => { $('#radio-relleno-v').textContent = Math.round(e.target.value * 100) + ' %'; });

$('#radio-guardar').addEventListener('click', async () => {
  const r = await api('POST', '/api/radio/config', {
    emisora: $('#radio-emisora').value,
    voz: $('#radio-voz').value,
    velocidad: Number($('#radio-velocidad').value),
    recordatorioMin: Number($('#radio-recordatorio').value),
    relleno: Number($('#radio-relleno').value),
    f5Url: $('#radio-f5').value,
    boletinMin: Number($('#radio-boletin').value),
    sucesos: $('#radio-sucesos').checked,
    dedicatorias: $('#radio-dedicatorias').checked,
  });
  $('#radio-guardado').textContent = r.ok ? 'Guardado. El locutor usará estos ajustes en su próxima frase.' : (r.datos.razon || 'Error');
  setTimeout(() => { $('#radio-guardado').textContent = ''; }, 5000);
  refrescaRadio();
});


// ---------------------------------------------------------------- mandos

$('#radio-saltar').addEventListener('click', async () => {
  await api('POST', '/api/radio/saltar', {});
  setTimeout(refrescaRadio, 1500);
});

$('#radio-encender').addEventListener('click', async () => {
  const encendida = radio.ultimo ? radio.ultimo.config.encendida : true;
  await api('POST', '/api/radio/config', { encendida: !encendida });
  refrescaRadio();
});

$('#radio-emitir').addEventListener('click', async () => {
  const texto = $('#radio-aviso').value.trim();
  if (!texto) { $('#radio-aviso').focus(); return; }
  const r = await api('POST', '/api/radio/aviso', { texto: texto });
  $('#radio-aviso-error').hidden = r.ok;
  $('#radio-aviso-error').textContent = r.ok ? '' : (r.datos.razon || 'Error');
  if (r.ok) $('#radio-aviso').value = '';
  setTimeout(refrescaRadio, 1000);
});

$('#radio-probar').addEventListener('click', async () => {
  const b = $('#radio-probar');
  b.disabled = true;
  $('#radio-prueba-estado').textContent = 'Generando… (5-10 s)';
  const r = await api('POST', '/api/radio/prueba', {
    texto: $('#radio-prueba').value, voz: $('#radio-voz').value, velocidad: Number($('#radio-velocidad').value),
  });
  b.disabled = false;
  if (!r.ok) { $('#radio-prueba-estado').textContent = r.datos.razon || 'Error'; return; }
  $('#radio-prueba-estado').textContent = 'Generada en ' + r.datos.segundos.toFixed(1) + ' s';
  const au = $('#radio-prueba-audio');
  au.src = r.datos.audio;
  au.hidden = false;
  au.play().catch(() => {});
});

// Escuchar, activar y borrar temas (delegado: las listas se repintan).
document.addEventListener('click', async (e) => {
  const esc = e.target.closest('[data-escuchar]');
  if (esc) {
    const au = $('#radio-escucha');
    const src = '/radio-archivos/' + esc.dataset.escuchar.split('/').map(encodeURIComponent).join('/');
    if (au.dataset.src === src && !au.paused) { au.pause(); esc.textContent = '▶'; return; }
    $$('[data-escuchar]').forEach((x) => { x.textContent = '▶'; });
    au.dataset.src = src;
    au.src = src;
    au.play().catch(() => {});
    esc.textContent = '⏸';
    return;
  }
  const borra = e.target.closest('[data-borra]');
  if (borra) {
    if (!confirm('¿Borrar ' + borra.dataset.borra + '? No se puede deshacer.')) return;
    await api('POST', '/api/radio/borra', { carpeta: borra.dataset.carpeta, archivo: borra.dataset.borra });
    refrescaRadio();
  }
});

document.addEventListener('change', async (e) => {
  const act = e.target.closest('[data-activa]');
  if (!act) return;
  await api('POST', '/api/radio/activa', { archivo: act.dataset.activa, activo: act.checked });
  refrescaRadio();
});


// ---------------------------------------------------------------- ordenar

// Con eventos de puntero y no con drag&drop de HTML: asi vale tambien con
// el dedo en el movil. Se coge por el asa ⠿.
$('#radio-temas').addEventListener('pointerdown', (e) => {
  const asa = e.target.closest('.asa');
  if (!asa || e.button > 0) return;
  e.preventDefault();
  const fila = asa.closest('.tema');
  const lista = $('#radio-temas');
  const antes = [...lista.querySelectorAll('.tema')].map((f) => f.dataset.archivo).join('|');
  radio.arrastre = { fila, lista, antes, y: e.clientY, subiendo: 0 };
  asa.setPointerCapture(e.pointerId);
  fila.classList.add('arrastrado');
  lista.classList.add('arrastrando');
});

$('#radio-temas').addEventListener('pointermove', (e) => {
  const ar = radio.arrastre;
  if (!ar) return;
  ar.y = e.clientY;
  mueveFila(ar);
  // Cerca del borde de la ventana, la pagina se desplaza sola.
  const borde = 70;
  const vel = e.clientY < borde ? -(borde - e.clientY) / 4 : e.clientY > innerHeight - borde ? (e.clientY - innerHeight + borde) / 4 : 0;
  if (vel && !ar.desplaza) {
    ar.desplaza = setInterval(() => { scrollBy(0, ar.vel); mueveFila(ar); }, 16);
  } else if (!vel && ar.desplaza) {
    clearInterval(ar.desplaza);
    ar.desplaza = null;
  }
  ar.vel = vel;
});

function mueveFila(ar) {
  const filas = [...ar.lista.querySelectorAll('.tema')].filter((f) => f !== ar.fila);
  const debajo = filas.find((f) => {
    const r = f.getBoundingClientRect();
    return ar.y < r.top + r.height / 2;
  });
  if (debajo) {
    if (ar.fila.nextElementSibling !== debajo) ar.lista.insertBefore(ar.fila, debajo);
  } else if (ar.lista.lastElementChild !== ar.fila) {
    ar.lista.appendChild(ar.fila);
  }
  [...ar.lista.querySelectorAll('.tema')].forEach((f, i) => { f.querySelector('.posicion').textContent = i + 1; });
}

async function sueltaFila() {
  const ar = radio.arrastre;
  if (!ar) return;
  if (ar.desplaza) clearInterval(ar.desplaza);
  ar.fila.classList.remove('arrastrado');
  ar.lista.classList.remove('arrastrando');
  const orden = [...ar.lista.querySelectorAll('.tema')].map((f) => f.dataset.archivo);
  if (orden.join('|') !== ar.antes) {
    await api('POST', '/api/radio/config', { orden: orden });
    if (radio.ultimo) radio.ultimo.config.orden = orden;
  }
  radio.arrastre = null;
  refrescaRadio();
}
$('#radio-temas').addEventListener('pointerup', sueltaFila);
$('#radio-temas').addEventListener('pointercancel', sueltaFila);

$('#radio-aleatorio').addEventListener('change', async (e) => {
  await api('POST', '/api/radio/config', { aleatorio: e.target.checked });
  refrescaRadio();
});


// ---------------------------------------------------------------- subir MP3

function sube(archivo, carpeta) {
  const fila = document.createElement('div');
  fila.className = 'item';
  fila.innerHTML = '<div class="item-cuerpo"><div class="item-meta">Subiendo ' + escapa(archivo.name)
    + '</div><div class="barra-subida"><div></div></div></div>';
  $('#radio-subidas').appendChild(fila);
  radio.subiendo++;
  const xhr = new XMLHttpRequest();
  xhr.open('POST', '/api/radio/sube?carpeta=' + carpeta + '&nombre=' + encodeURIComponent(archivo.name));
  xhr.setRequestHeader('X-Naves-Admin', '1');
  xhr.setRequestHeader('Content-Type', 'audio/mpeg');
  xhr.upload.onprogress = (ev) => {
    if (ev.lengthComputable) fila.querySelector('.barra-subida > div').style.width = (100 * ev.loaded / ev.total) + '%';
  };
  xhr.onloadend = () => {
    radio.subiendo--;
    let datos = {};
    try { datos = JSON.parse(xhr.responseText); } catch (e) { /* nada */ }
    if (xhr.status === 200) {
      fila.remove();
    } else {
      fila.innerHTML = '<div class="item-cuerpo"><div class="item-texto" style="color:var(--mal)">'
        + escapa(archivo.name + ': ' + (datos.razon || 'no se pudo subir')) + '</div></div>';
      setTimeout(() => fila.remove(), 8000);
    }
    refrescaRadio();
  };
  xhr.send(archivo);
}

function preparaSoltar(zona, input, carpeta) {
  input.addEventListener('change', () => { for (const f of input.files) sube(f, carpeta); input.value = ''; });
  zona.addEventListener('dragover', (e) => { e.preventDefault(); zona.classList.add('encima'); });
  zona.addEventListener('dragleave', () => zona.classList.remove('encima'));
  zona.addEventListener('drop', (e) => {
    e.preventDefault();
    zona.classList.remove('encima');
    for (const f of e.dataTransfer.files) {
      if (/\.mp3$/i.test(f.name)) sube(f, carpeta);
    }
  });
}
preparaSoltar($('#radio-soltar'), $('#radio-archivos'), 'musica');
preparaSoltar($('#radio-archivos-cort').parentElement, $('#radio-archivos-cort'), 'cortinillas');


// .../#radio abre directamente esta pestaña.
if (location.hash === '#radio') {
  const p = document.querySelector('.pestana[data-vista="radio"]');
  if (p) p.click();
}

// Cada 2 s con la pestaña a la vista; cada 15 s si no (para el contador).
refrescaRadio();
setInterval(() => {
  const visible = $('#vista-radio').classList.contains('activa');
  if (visible || Date.now() % 15000 < 2000) refrescaRadio();
}, 2000);
