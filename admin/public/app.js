/*
 * Mando de eventos — lo que corre en el navegador.
 *
 * Aqui no se decide nada del mundo: cada cambio del formulario se manda a
 * /api/previsualiza y lo que se enseña es lo que contesta el servidor de la
 * app, que usa las mismas reglas que el servidor del juego. La pantalla es
 * un editor con vista previa, no una segunda copia de las reglas.
 */
'use strict';

const $ = (sel, raiz) => (raiz || document).querySelector(sel);
const $$ = (sel, raiz) => Array.from((raiz || document).querySelectorAll(sel));

const NOMBRE_TIPO = { descubrimiento: 'Hallazgo', escasez: 'Escasez', batalla: 'Batalla' };
const COLOR_TIPO = { descubrimiento: 'var(--hallazgo)', escasez: 'var(--escasez)', batalla: 'var(--batalla)' };

const estado = {
  catalogo: null,
  plan: null,
  vista: null,
  campana: '',
  ultimo: null,
  previaPendiente: null,
  secuencia: 0,
};


// ---------------------------------------------------------------- red

async function api(metodo, ruta, cuerpo) {
  const opciones = { method: metodo, headers: {} };
  if (cuerpo !== undefined) {
    opciones.headers['Content-Type'] = 'application/json';
    opciones.headers['X-Naves-Admin'] = '1';
    opciones.body = JSON.stringify(cuerpo);
  }
  const res = await fetch(ruta, opciones);
  let datos = {};
  try { datos = await res.json(); } catch (e) { /* respuesta vacia */ }
  return { ok: res.ok, codigo: res.status, datos: datos };
}


// ---------------------------------------------------------------- formatos

function hora(ms) {
  const d = new Date(ms);
  const hoy = new Date();
  const mismoDia = d.toDateString() === hoy.toDateString();
  const hm = d.toLocaleTimeString('es-ES', { hour: '2-digit', minute: '2-digit' });
  return mismoDia ? hm : d.toLocaleDateString('es-ES', { weekday: 'short', day: 'numeric', month: 'short' }) + ' ' + hm;
}

function dentroDe(ms) {
  const s = Math.round(ms / 1000);
  if (s < 0) return 'hace ' + dentroDe(-ms).replace(/^en /, '');
  if (s < 60) return 'en ' + s + ' s';
  const m = Math.round(s / 60);
  if (m < 90) return 'en ' + m + ' min';
  const h = m / 60;
  if (h < 36) return 'en ' + (Math.round(h * 10) / 10).toString().replace('.', ',') + ' h';
  return 'en ' + Math.round(h / 24) + ' días';
}

function aLocal(ms) {
  const d = new Date(ms);
  const dos = (n) => String(n).padStart(2, '0');
  return d.getFullYear() + '-' + dos(d.getMonth() + 1) + '-' + dos(d.getDate()) + 'T' + dos(d.getHours()) + ':' + dos(d.getMinutes());
}

function inicioElegido() {
  const v = $('#inicio').value;
  const t = v ? new Date(v).getTime() : NaN;
  return isFinite(t) ? t : Date.now() + 2 * 60000;
}

function escapa(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function ciudades() {
  const out = [];
  for (const sys of (estado.catalogo && estado.catalogo.sistemas) || []) {
    if (!sys.admite) continue;
    for (const p of sys.planetas) for (const c of p.ciudades) out.push(Object.assign({ planeta: p.nombre }, c));
  }
  return out;
}

function nombreCiudad(id) {
  const c = ciudades().find((x) => x.id === id);
  return c ? c.nombre : id;
}

function nombreFaccion(id) {
  const f = ((estado.catalogo && estado.catalogo.facciones) || []).find((x) => x.id === id);
  return f ? f.nombre : id;
}


// ---------------------------------------------------------------- pestañas

$$('.pestana').forEach((b) => b.addEventListener('click', () => {
  $$('.pestana').forEach((x) => x.classList.toggle('activa', x === b));
  $$('.vista').forEach((v) => v.classList.toggle('activa', v.id === 'vista-' + b.dataset.vista));
}));


// ---------------------------------------------------------------- estado general

async function refresca() {
  let r;
  try {
    r = await api('GET', '/api/estado');
  } catch (e) {
    pintaLuces(null);
    return;
  }
  const d = r.datos;
  estado.ultimo = d;
  const catalogoNuevo = !estado.catalogo && d.catalogo;
  estado.catalogo = d.catalogo;
  pintaLuces(d);
  pintaCola(d);
  pintaRespuestas(d);
  if (catalogoNuevo && estado.plan) pintaPlan();
  $('#aviso-ia').hidden = !!d.credenciales;
  $('#aviso-ia').textContent = d.credenciales ? '' : avisoIaApagada(d);
}

// El mensaje depende de QUE MOTOR esta elegido: con Claude, falta una
// clave; con el servidor local, falta que este arrancado. Son problemas
// distintos y la solucion que se enseña tiene que ser la que toca.
function avisoIaApagada(d) {
  if (d.backend === 'llamacpp') {
    return 'No hay ningún servidor de llama.cpp respondiendo. Arráncalo y reinicia la app '
      + '(o revisa LLAMACPP_URL). Mientras tanto puedes crear eventos a mano.';
  }
  if (d.backend === 'omniroute') {
    return 'OmniRoute no responde. Arráncalo (http://localhost:20128) y reinicia la app '
      + '(o revisa OMNIROUTE_URL). Mientras tanto puedes crear eventos a mano.';
  }
  return 'No se han encontrado credenciales de Claude: define ANTHROPIC_API_KEY y reinicia la app '
    + 'para usar la IA. Mientras tanto puedes crear eventos a mano.';
}

function pintaLuces(d) {
  const luces = [];
  if (!d) {
    luces.push(['mal', 'App sin respuesta']);
  } else {
    luces.push(d.catalogo ? ['bien', 'Mundo: ' + ciudades().length + ' ciudades'] : ['mal', 'Sin catálogo: arranca el juego']);
    if (d.servidorDormido) luces.push(['mal', d.pendientes.length + ' cartas sin leer: ¿juego apagado?']);
    else if (d.pendientes.length) luces.push(['ojo', d.pendientes.length + ' cartas en el buzón']);
    else luces.push(['bien', 'Buzón al día']);
    luces.push(d.credenciales ? ['bien', 'IA: ' + d.modelo] : ['ojo', (d.backendEtiqueta || 'IA') + ' no disponible']);
  }
  $('#luces').innerHTML = luces.map(([c, t]) => '<span class="luz ' + c + '">' + escapa(t) + '</span>').join('');
}


// ---------------------------------------------------------------- idea -> plan

$('#inicio').value = aLocal(Date.now() + 10 * 60000);

$('#desarrollar').addEventListener('click', async () => {
  const idea = $('#idea').value.trim();
  if (!idea) { $('#idea').focus(); return; }
  $('#desarrollar').disabled = true;
  $('#a-mano').disabled = true;
  $('#pensando-texto').textContent = (estado.ultimo && estado.ultimo.backend === 'llamacpp')
    ? 'El modelo local está desarrollando la idea. Con un modelo pequeño puede tardar varios minutos: no hace falta gastar nada de una API, pero es más lento.'
    : 'La IA está desarrollando la idea. Suele tardar entre veinte segundos y un minuto.';
  $('#pensando').hidden = false;
  $('#error-idea').hidden = true;
  try {
    const r = await api('POST', '/api/idea', { idea: idea, inicio: inicioElegido() });
    if (!r.ok) {
      muestraError(r.datos.razon || ('Error ' + r.codigo));
      return;
    }
    estado.plan = r.datos.plan;
    estado.vista = r.datos.vista;
    estado.campana = r.datos.vista.campana;
    pintaPlan();
  } catch (e) {
    muestraError('No se pudo hablar con la app: ' + e.message);
  } finally {
    $('#desarrollar').disabled = false;
    $('#a-mano').disabled = false;
    $('#pensando').hidden = true;
  }
});

$('#a-mano').addEventListener('click', async () => {
  const r = await api('GET', '/api/plan-manual');
  if (!r.ok) { muestraError(r.datos.razon || 'No hay catálogo del mundo.'); return; }
  $('#error-idea').hidden = true;
  estado.plan = r.datos.plan;
  estado.plantilla = r.datos.evento;
  estado.campana = '';
  estado.vista = null;
  pintaPlan();
  pidePrevia();
});

function muestraError(texto) {
  $('#error-idea').textContent = texto;
  $('#error-idea').hidden = false;
}


// ---------------------------------------------------------------- editor del plan

function opciones(select, valores, actual) {
  select.innerHTML = valores.map(([v, t]) => '<option value="' + escapa(v) + '"' + (v === actual ? ' selected' : '') + '>' + escapa(t) + '</option>').join('');
}

function pintaPlan() {
  const p = estado.plan;
  if (!p) return;
  $('#plan').hidden = false;
  $('#plan-titulo').value = p.titulo || '';
  $('#plan-resumen').textContent = p.resumen || '';
  const lim = $('#plan-limitaciones');
  lim.hidden = !(p.limitaciones && p.limitaciones.length);
  $('ul', lim).innerHTML = (p.limitaciones || []).map((l) => '<li>' + escapa(l) + '</li>').join('');
  $('#plan-campana').textContent = estado.campana || '';

  const cont = $('#eventos');
  cont.innerHTML = '';
  p.eventos.forEach((ev, i) => cont.appendChild(tarjetaEvento(ev, i)));
  pintaVeredictos();
}

function tarjetaEvento(ev, i) {
  const nodo = $('#plantilla-evento').content.firstElementChild.cloneNode(true);
  nodo.dataset.indice = i;
  const cat = estado.catalogo || { tipos: [], recursos: [], facciones: [] };
  opciones($('[data-campo="tipo"]', nodo), cat.tipos.map((t) => [t, NOMBRE_TIPO[t] || t]), ev.tipo);
  opciones($('[data-campo="ciudadId"]', nodo), ciudades().map((c) => [c.id, c.nombre]), ev.ciudadId);
  opciones($('[data-campo="recurso"]', nodo), cat.recursos.map((r) => [r, r]), ev.recurso);
  const armadas = [['', '—']].concat(cat.facciones.filter((f) => f.combate).map((f) => [f.id, f.nombre]));
  opciones($('[data-campo="faccionA"]', nodo), armadas, ev.faccionA || '');
  opciones($('[data-campo="faccionB"]', nodo), armadas, ev.faccionB || '');

  for (const input of $$('[data-campo]', nodo)) {
    const campo = input.dataset.campo;
    if (input.tagName !== 'SELECT') {
      const v = ev[campo];
      input.value = (input.type === 'number' && (v === 0 && ['duracionMin', 'recuperacionMin'].includes(campo))) ? '' : (v == null ? '' : v);
    }
    input.addEventListener('input', () => cambia(i, campo, input));
  }
  $('.quitar', nodo).addEventListener('click', () => {
    estado.plan.eventos.splice(i, 1);
    pintaPlan();
    pidePrevia();
  });
  if (ev.porque) { $('.porque', nodo).hidden = false; $('.porque', nodo).textContent = ev.porque; }
  ajustaTipo(nodo, ev);
  return nodo;
}

function ajustaTipo(nodo, ev) {
  nodo.dataset.tipo = ev.tipo;
  const chip = $('.chip.tipo', nodo);
  chip.className = 'chip tipo ' + ev.tipo;
  chip.textContent = NOMBRE_TIPO[ev.tipo] || ev.tipo;
  for (const campo of $$('.campo', nodo)) {
    const clases = Array.from(campo.classList).filter((c) => c.startsWith('solo-'));
    if (clases.length === 0) continue;
    campo.hidden = !clases.includes('solo-' + ev.tipo);
  }
  $('.nombre-cuantos', nodo).textContent = ev.tipo === 'batalla' ? 'Naves en total' : 'Rocas';
  const texto = $('[data-campo="texto"]', nodo).value || '';
  const max = (estado.catalogo && estado.catalogo.limites.maxTexto) || 240;
  const cuenta = $('.cuenta-texto', nodo);
  cuenta.textContent = texto.length + ' / ' + max;
  cuenta.classList.toggle('pasado', texto.length > max);
}

function cambia(i, campo, input) {
  const ev = estado.plan.eventos[i];
  if (!ev) return;
  let v = input.value;
  if (input.type === 'number') v = v === '' ? 0 : Number(v);
  ev[campo] = v;
  const nodo = input.closest('.evento');
  if (campo === 'tipo') {
    // Al cambiar de tipo, lo que no tiene sentido se pone a su valor
    // neutro: una escasez no lleva facciones ni una batalla impacto.
    if (v === 'batalla') {
      ev.impacto = 0;
      if (!ev.faccionA) ev.faccionA = 'guardia';
      if (!ev.faccionB) ev.faccionB = 'pirata';
      if (!ev.cuantos) ev.cuantos = 8;
      if (!ev.bandoA) ev.bandoA = Math.round(ev.cuantos / 2);
    } else {
      ev.faccionA = ''; ev.faccionB = ''; ev.bandoA = 0;
      if (v === 'escasez' && !(ev.impacto > 0)) ev.impacto = 0.4;
      if (v === 'descubrimiento' && !(ev.impacto < 0)) ev.impacto = -0.35;
      if (v === 'descubrimiento' && !ev.mena) ev.mena = 45;
      if (v === 'escasez' && !ev.volumen) ev.volumen = 600;
    }
    const nuevo = tarjetaEvento(ev, i);
    nodo.replaceWith(nuevo);
  } else {
    ajustaTipo(nodo, ev);
  }
  pidePrevia();
}

$('#plan-titulo').addEventListener('input', () => { if (estado.plan) estado.plan.titulo = $('#plan-titulo').value; });
$('#inicio').addEventListener('input', () => { if (estado.plan) pidePrevia(); });

$('#anadir').addEventListener('click', () => {
  if (!estado.plan) return;
  const ultimo = estado.plan.eventos[estado.plan.eventos.length - 1];
  const base = Object.assign({}, estado.plantilla || {
    clave: 'evento', tipo: 'escasez', ciudadId: (ciudades()[0] || {}).id || '', recurso: (estado.catalogo.recursos || [])[0],
    duracionMin: 0, recuperacionMin: 0, cuantos: 6, mena: 45, volumen: 600, impacto: 0.4,
    faccionA: '', faccionB: '', bandoA: 0, titulo: '', texto: '', porque: '',
  });
  base.minutosDesdeInicio = ultimo ? (Number(ultimo.minutosDesdeInicio) || 0) + 15 : 0;
  if (ultimo) base.ciudadId = ultimo.ciudadId;
  estado.plan.eventos.push(base);
  pintaPlan();
  pidePrevia();
});


// ---------------------------------------------------------------- vista previa

function pidePrevia() {
  clearTimeout(estado.previaPendiente);
  $('#enviar').disabled = true;
  pintaEstadoEnvio('Comprobando…', '');
  estado.previaPendiente = setTimeout(async () => {
    const yo = ++estado.secuencia;
    const r = await api('POST', '/api/previsualiza', { plan: estado.plan, inicio: inicioElegido(), campana: estado.campana || undefined });
    // Si mientras tanto el administrador ha seguido tecleando, esta
    // respuesta ya es vieja: la que vale es la ultima que se pidio.
    if (yo !== estado.secuencia) return;
    if (!r.ok) { pintaEstadoEnvio(r.datos.razon || 'Error', 'mal'); return; }
    estado.vista = r.datos.vista;
    if (!estado.campana) estado.campana = estado.vista.campana;
    $('#plan-campana').textContent = estado.campana;
    pintaVeredictos();
  }, 350);
}

function pintaVeredictos() {
  const v = estado.vista;
  const tarjetas = $$('#eventos .evento');
  if (!v) { pintaLinea(); return; }
  tarjetas.forEach((nodo, i) => {
    const f = v.filas[i];
    const caja = $('.veredicto', nodo);
    if (!f) { caja.innerHTML = ''; return; }
    let html = '';
    if (f.ok) {
      html += '<div class="linea"><span class="bien">✓ Entraría</span><span class="cuando">'
        + escapa(hora(f.evento.inicio)) + ' → ' + escapa(hora(f.evento.finEfecto)) + ' · ' + escapa(dentroDe(f.evento.inicio - Date.now())) + '</span></div>';
      for (const a of f.ajustes) html += '<div class="linea"><span class="ojo">⚠</span><span class="ojo">' + escapa(a) + '</span></div>';
    } else {
      html += '<div class="linea"><span class="mal">✕ No entraría:</span><span class="mal">' + escapa(f.razon) + '</span></div>';
    }
    caja.innerHTML = html;
  });
  pintaLinea();
  const malos = v.filas.filter((f) => !f.ok).length;
  const ajustes = v.filas.reduce((s, f) => s + f.ajustes.length, 0);
  if (v.avisos.length) pintaEstadoEnvio(v.avisos.join(' '), 'mal');
  else if (malos) pintaEstadoEnvio(malos + ' de ' + v.filas.length + ' eventos no entrarían. Se manda todo o nada.', 'mal');
  else pintaEstadoEnvio(v.filas.length + ' eventos listos' + (ajustes ? ' (' + ajustes + ' ajustes: revísalos)' : '') + '.', 'bien');
  $('#enviar').disabled = !v.todoOk;
}

function pintaLinea() {
  const v = estado.vista;
  const caja = $('#linea-tiempo');
  if (!v || !v.filas.length) { caja.innerHTML = '<p class="vacio">Sin eventos.</p>'; return; }
  const t0 = inicioElegido();
  let t1 = t0 + 30 * 60000;
  for (const f of v.filas) {
    const fin = f.ok ? f.evento.finEfecto : f.carta.inicio + 30 * 60000;
    if (fin > t1) t1 = fin;
  }
  const escala = (t) => ((t - t0) / (t1 - t0)) * 100;
  let html = '';
  v.filas.forEach((f, i) => {
    const ini = f.ok ? f.evento.inicio : f.carta.inicio;
    const fin = f.ok ? f.evento.finEfecto : ini + 5 * 60000;
    const tipo = f.carta.tipo;
    const nombre = (estado.plan.eventos[i] && estado.plan.eventos[i].titulo) || (NOMBRE_TIPO[tipo] || tipo) + ' · ' + nombreCiudad(f.carta.ciudadId);
    html += '<div class="lt-fila"><span class="lt-nombre" title="' + escapa(nombre) + '">' + escapa(nombre) + '</span>'
      + '<div class="lt-pista"><span class="lt-barra' + (f.ok ? '' : ' mal') + '" style="left:' + escala(ini).toFixed(2) + '%;width:'
      + Math.max(0.6, escala(fin) - escala(ini)).toFixed(2) + '%;background:' + (COLOR_TIPO[tipo] || 'var(--acento)') + '"></span></div></div>';
  });
  html += '<div class="lt-fila"><span></span><div class="item-meta" style="display:flex;justify-content:space-between"><span>'
    + escapa(hora(t0)) + '</span><span>' + escapa(hora((t0 + t1) / 2)) + '</span><span>' + escapa(hora(t1)) + '</span></div></div>';
  caja.innerHTML = html;
}

function pintaEstadoEnvio(texto, clase) {
  const e = $('#estado-envio');
  e.textContent = texto;
  e.className = 'estado-envio ' + (clase || '');
}

$('#enviar').addEventListener('click', async () => {
  if (!estado.plan) return;
  const eventos = estado.plan.eventos.length;
  if (!confirm('¿Mandar ' + eventos + (eventos === 1 ? ' evento' : ' eventos') + ' al juego? Lo que ya haya empezado no se podrá anular.')) return;
  $('#enviar').disabled = true;
  const r = await api('POST', '/api/envia', { plan: estado.plan, inicio: inicioElegido(), campana: estado.campana || undefined });
  if (!r.ok) {
    if (r.datos.vista) { estado.vista = r.datos.vista; pintaVeredictos(); }
    pintaEstadoEnvio(r.datos.razon || 'No se pudo mandar.', 'mal');
    return;
  }
  pintaEstadoEnvio('Mandado: ' + r.datos.cartas.length + ' cartas en el buzón (campaña ' + r.datos.campana + '). El juego las leerá en unos segundos.', 'bien');
  // Una campaña mandada no se vuelve a mandar desde el mismo formulario:
  // repetirla generaria los mismos ids y el servidor la rechazaria. Se
  // limpia y se enseña la cola.
  estado.plan = null;
  estado.vista = null;
  estado.campana = '';
  setTimeout(() => {
    $('#plan').hidden = true;
    $('#idea').value = '';
    $$('.pestana').find((b) => b.dataset.vista === 'cola').click();
    refresca();
  }, 1200);
});


// ---------------------------------------------------------------- cola

function pintaCola(d) {
  const c = d.cola;
  $('#contador-cola').textContent = (c.programados.length + c.enCurso.length) || '';
  pintaLista('#cola-programados', c.programados, 'programado', 'Nada programado.');
  pintaLista('#cola-curso', c.enCurso, 'curso', 'No hay nada en marcha.');
  pintaLista('#cola-recuperando', c.recuperando, 'recuperando', 'Ningún precio está volviendo a su sitio.');
}

function pintaLista(sel, filas, fase, vacio) {
  const caja = $(sel);
  if (!filas.length) { caja.innerHTML = '<p class="vacio">' + escapa(vacio) + '</p>'; return; }
  const ahora = Date.now();
  caja.innerHTML = filas.map((e) => {
    let meta = '';
    let barra = '';
    if (fase === 'programado') meta = 'Empieza ' + hora(e.inicio) + ' (' + dentroDe(e.inicio - ahora) + ')';
    if (fase === 'curso') {
      meta = 'Acaba ' + hora(e.finEfecto) + ' (' + dentroDe(e.finEfecto - ahora) + ')';
      if (e.tipo === 'batalla') meta += ' · ' + nombreFaccion(e.faccionA) + ' ' + e.fuerzaA + ' – ' + e.fuerzaB + ' ' + nombreFaccion(e.faccionB) + (e.resuelta ? ' · decidida' : '');
      else meta += ' · quedan ' + e.restante + ' de ' + e.volumen + ' u';
      const p = Math.max(0, Math.min(1, (ahora - e.inicio) / (e.finEfecto - e.inicio)));
      barra = '<div class="progreso"><span style="width:' + (p * 100).toFixed(1) + '%"></span></div>';
    }
    if (fase === 'recuperando') meta = 'Precio normal ' + hora(e.finRecuperacion) + ' (' + dentroDe(e.finRecuperacion - ahora) + ')';
    const acciones = fase === 'programado'
      ? '<button class="boton pequeno peligro" data-anula="' + escapa(e.id) + '">Anular</button>'
        + (e.campana ? '<button class="boton pequeno peligro" data-anula-campana="' + escapa(e.campana) + '">Anular campaña</button>' : '')
      : '';
    return '<div class="item"><div class="item-cuerpo">'
      + '<div class="item-arriba"><span class="chip ' + e.tipo + '">' + escapa(NOMBRE_TIPO[e.tipo] || e.tipo) + '</span>'
      + '<span class="item-titulo">' + escapa(e.titulo || (e.recurso + ' · ' + e.ciudad)) + '</span>'
      + '<span class="item-meta">' + escapa(e.origen === 'admin' ? 'admin' : 'sorteo') + (e.campana ? ' · ' + escapa(e.campana) : '') + '</span></div>'
      + '<p class="item-texto">' + escapa(e.texto) + '</p>'
      + '<div class="item-meta">' + escapa(meta) + '</div>' + barra
      + '</div><div class="item-acciones">' + acciones + '</div></div>';
  }).join('');
}

document.addEventListener('click', async (ev) => {
  const b = ev.target.closest('[data-anula], [data-anula-campana]');
  if (!b) return;
  const id = b.dataset.anula;
  const campana = b.dataset.anulaCampana;
  const que = id ? 'este evento' : 'todo lo que falte por empezar de la campaña ' + campana;
  if (!confirm('¿Anular ' + que + '?')) return;
  b.disabled = true;
  await api('POST', '/api/anula', id ? { id: id } : { campana: campana });
  b.textContent = 'Pedido…';
  setTimeout(refresca, 6000);
});


// ---------------------------------------------------------------- respuestas

function pintaRespuestas(d) {
  const caja = $('#lista-respuestas');
  const rs = d.respuestas || [];
  const malas = rs.filter((r) => !r.resultado.ok && (Date.now() - r.resultado.procesado) < 3600000).length;
  $('#contador-resp').textContent = malas ? malas + ' ✕' : '';
  if (!rs.length) { caja.innerHTML = '<p class="vacio">El servidor todavía no ha contestado ninguna carta.</p>'; return; }
  caja.innerHTML = rs.map((r) => {
    const c = r.carta || {};
    const que = c.accion === 'anular'
      ? 'Anular ' + (c.id || ('campaña ' + c.campana))
      : ((NOMBRE_TIPO[c.tipo] || c.tipo || 'Carta ilegible') + (c.ciudadId ? ' · ' + nombreCiudad(c.ciudadId) : '') + (c.titulo ? ' · ' + c.titulo : ''));
    return '<div class="item"><div class="item-cuerpo">'
      + '<div class="item-arriba"><span class="' + (r.resultado.ok ? 'resp-ok' : 'resp-mal') + '">' + (r.resultado.ok ? '✓ Aceptada' : '✕ Rechazada') + '</span>'
      + '<span class="item-titulo">' + escapa(que) + '</span></div>'
      + (r.resultado.razon ? '<p class="item-texto">' + escapa(r.resultado.razon) + '</p>' : '')
      + (r.resultado.anulados && r.resultado.anulados.length ? '<p class="item-texto">Anulados: ' + escapa(r.resultado.anulados.join(', ')) + '</p>' : '')
      + (r.resultado.ajustes && r.resultado.ajustes.length ? '<ul class="ajustes">' + r.resultado.ajustes.map((a) => '<li>' + escapa(a) + '</li>').join('') + '</ul>' : '')
      + '<div class="item-meta">' + escapa(hora(r.resultado.procesado)) + ' · ' + escapa(r.archivo) + '</div>'
      + '</div></div>';
  }).join('');
}


// ---------------------------------------------------------------- admins del editor de mapa

let admins = [];

async function refrescaAdmins() {
  let r;
  try { r = await api('GET', '/api/admins'); } catch (e) { return; }
  if (r.ok) pintaAdmins(r.datos);
}

function pintaAdmins(d) {
  admins = (d.pilotos || []).map((p) => p.nombre);
  $('#contador-admins').textContent = admins.length ? String(admins.length) : '';
  const caja = $('#lista-admins');
  if (!admins.length) {
    caja.innerHTML = '<p class="vacio">Todavía no hay ningún admin: nadie puede abrir el editor de mapa.</p>';
  } else {
    caja.innerHTML = (d.pilotos || []).map((p, i) => '<div class="item"><div class="item-cuerpo"><div class="item-arriba">'
      + '<span class="' + (p.existe ? 'resp-ok' : 'resp-mal') + '">' + (p.existe ? '✓ existe' : '? sin crear') + '</span>'
      + '<span class="item-titulo">' + escapa(p.nombre) + '</span>'
      + '<button class="boton pequeno peligro quitar-admin" data-i="' + i + '">Quitar</button>'
      + '</div></div></div>').join('');
    $$('.quitar-admin', caja).forEach((b) => b.addEventListener('click', () => {
      guardaAdmins(admins.filter((_, j) => j !== Number(b.dataset.i)));
    }));
  }
  $('#pilotos-conocidos').innerHTML = (d.conocidos || []).filter((n) => !admins.some((a) => a.toLowerCase() === n.toLowerCase()))
    .map((n) => '<option value="' + escapa(n) + '">').join('');
}

async function guardaAdmins(lista) {
  const r = await api('POST', '/api/admins', { pilotos: lista });
  const aviso = $('#aviso-admins');
  aviso.hidden = r.ok;
  aviso.textContent = r.ok ? '' : ((r.datos && r.datos.razon) || 'No se pudo guardar.');
  if (r.ok) pintaAdmins(r.datos);
}

$('#anadir-admin').addEventListener('click', () => {
  const n = $('#nuevo-admin').value.trim();
  if (!n) return;
  $('#nuevo-admin').value = '';
  guardaAdmins(admins.concat([n]));
});
$('#nuevo-admin').addEventListener('keydown', (e) => { if (e.key === 'Enter') $('#anadir-admin').click(); });


refresca();
setInterval(refresca, 5000);
refrescaAdmins();
setInterval(refrescaAdmins, 15000);
