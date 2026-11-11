// ESQUEMA DE LOS SISTEMAS DE LA FREELANCER (server/sistemas_nave/)
//
//     node tools/sistemas_esquema.js [salida.html] [--roto pieza,pieza] [--corta linea,linea]
//
// Planta de la nave con cada pieza y cada linea de las cinco redes, sacada
// del plano de verdad, y al lado las fichas de las piezas. Con --roto o
// --corta pinta lo que deja de funcionar: sirve para ver de un vistazo que
// hace una averia antes de jugarla.
const fs = require('fs');
const path = require('path');
const S = require('../server/sistemas_nave');

const args = process.argv.slice(2);
const opt = (k) => { const i = args.indexOf(k); return i >= 0 ? (args[i + 1] || '').split(',').filter(Boolean) : []; };
const salida = args.find((a) => a.endsWith('.html')) || path.join(__dirname, 'sistemas_esquema.html');
const estado = { salud: Object.fromEntries(opt('--roto').map((id) => [id, 0])), lineas: Object.fromEntries(opt('--corta').map((id) => [id, 'cortada'])) };
const fichasPedidas = opt('--fichas');

const plano = S.planoParaCliente();
const r = S.resuelve(estado, { modulos: { colector: 1, red: 1, sifon: 1, frio: 1, contencion: 1 } });

// Planta: X a la derecha (estribor), Y hacia arriba (proa).
const ESC = 19, X0 = -18.8, Y1 = 20.5, ANCHO = 37.6, LARGO = 39.5;
const px = (x) => ((x - X0) * ESC).toFixed(1);
const py = (y) => ((Y1 - y) * ESC).toFixed(1);
const W = ANCHO * ESC, H = LARGO * ESC;

const COLOR_FAMILIA = {
    energia: '#e5484d', distribucion: '#f5a524', avionica: '#3e9bff', propulsion: '#8e8cff', viaje: '#c084fc',
    termica: '#30c48d', combustible: '#b07cf7', defensa: '#22d3ee', armas: '#fb7185', vida: '#a3e635',
    utilidad: '#fbbf24', modulo: '#94a3b8',
};
const ORDEN_RED = ['potencia', 'auxiliar', 'datos', 'refrigerante', 'combustible'];

// Silueta aproximada (del generador): casco, cuello y morro, gondolas, alas.
const silueta = [
    // ala de babor y de estribor
    `<polygon class="ala" points="${[[-12.45, -7.4], [-14.6, -5.6], [-16.5, -1.2], [-17.9, -1.0], [-18.1, -2.6], [-17.6, -9.0], [-16.4, -12.5], [-13.8, -18.4], [-12.45, -18.6]].map(([x, y]) => `${px(x)},${py(y)}`).join(' ')}"/>`,
    `<polygon class="ala" points="${[[12.45, -7.4], [14.6, -5.6], [16.5, -1.2], [17.9, -1.0], [18.1, -2.6], [17.6, -9.0], [16.4, -12.5], [13.8, -18.4], [12.45, -18.6]].map(([x, y]) => `${px(x)},${py(y)}`).join(' ')}"/>`,
    `<rect class="casco" x="${px(-5)}" y="${py(5.2)}" width="${10 * ESC}" height="${22.6 * ESC}" rx="${1.6 * ESC}"/>`,
    `<rect class="casco" x="${px(-2.2)}" y="${py(9.2)}" width="${4.4 * ESC}" height="${5.2 * ESC}"/>`,
    `<path class="casco" d="M${px(-2.4)},${py(9.0)} C${px(-2.6)},${py(14)} ${px(-1.4)},${py(18.4)} ${px(0)},${py(19.1)} C${px(1.4)},${py(18.4)} ${px(2.6)},${py(14)} ${px(2.4)},${py(9.0)} Z"/>`,
    `<rect class="gondola" x="${px(-12.6)}" y="${py(2.2)}" width="${6.4 * ESC}" height="${17.4 * ESC}" rx="${1.4 * ESC}"/>`,
    `<rect class="gondola" x="${px(6.2)}" y="${py(2.2)}" width="${6.4 * ESC}" height="${17.4 * ESC}" rx="${1.4 * ESC}"/>`,
    `<line class="mamparo" x1="${px(-5)}" y1="${py(-3.6)}" x2="${px(5)}" y2="${py(-3.6)}"/>`,
    `<text class="zona" x="${px(0)}" y="${py(-11)}">BODEGA</text>`,
    `<text class="zona" x="${px(0)}" y="${py(0.6)}">HABITÁCULO</text>`,
    `<text class="zona" x="${px(0)}" y="${py(15.5)}">CABINA</text>`,
];

const lineasSvg = plano.lineas.filter((l) => !l.requiereModulo || r.lineas !== undefined).map((l) => {
    const off = (ORDEN_RED.indexOf(l.red) - 2) * 0.13;
    const pts = l.recorrido.map(([x, y]) => `${px(x + off)},${py(y + off)}`).join(' ');
    const rota = estado.lineas[l.id];
    return `<polyline class="linea ${l.red}${rota ? ' cortada' : ''}" points="${pts}"><title>${l.nombre || l.id} · ${l.longitud} m</title></polyline>`;
});

const ETIQUETAS = new Set(['reactor', 'cuadro', 'bateria', 'convertidor', 'condensador', 'fcc_a', 'fcc_b', 'imu', 'nodo_proa', 'nodo_popa',
    'curvatura', 'salto', 'escudo_gen', 'colector_frio', 'soporte_vital', 'hidraulica', 'motor_1', 'motor_2', 'motor_3', 'motor_4',
    'radiador_b', 'radiador_e', 'deposito_b', 'deposito_e', 'torreta', 'consola']);
const piezasSvg = plano.piezas.map((p) => {
    const t = plano.tipos[p.tipo];
    const [w, l] = Math.abs(p.giro || 0) % 180 === 90 ? [t.medidas[1], t.medidas[0]] : t.medidas;
    const e = r.piezas[p.id];
    const cls = !e ? 'ausente' : !e.op ? 'apagada' : e.rend < 1 ? 'tocada' : 'bien';
    const fill = COLOR_FAMILIA[t.familia] || '#888';
    const rect = `<rect class="pieza ${cls}" x="${px(p.pos[0] - w / 2)}" y="${py(p.pos[1] + l / 2)}" width="${Math.max(4, w * ESC)}" height="${Math.max(4, l * ESC)}" fill="${fill}" rx="2"><title>${p.nombre} — ${t.nombre} ${t.modelo}</title></rect>`;
    const corto = { fcc_a: 'FCC-A', fcc_b: 'FCC-B', imu: 'IMU', nodo_proa: 'Nodo', nodo_popa: 'Nodo', colector_frio: 'Colector',
        soporte_vital: 'Soporte vital', escudo_gen: 'Escudo', motor_1: 'M1', motor_2: 'M2', motor_3: 'M3', motor_4: 'M4',
        radiador_b: 'Radiador', radiador_e: 'Radiador', deposito_b: 'Depósito', deposito_e: 'Depósito' }[p.id] || p.nombre.split(' ')[0];
    const txt = ETIQUETAS.has(p.id) ? `<text class="etq" x="${px(p.pos[0])}" y="${(Number(py(p.pos[1])) + 4).toFixed(1)}">${corto}</text>` : '';
    return rect + txt;
});

const leyenda = ORDEN_RED.map((k, i) => `<g transform="translate(16,${18 + i * 22})"><line class="linea ${k}" x1="0" y1="0" x2="34" y2="0"/><text class="ley" x="42" y="4">${plano.redes[k].nombre} · ${plano.redes[k].detalle}</text></g>`).join('');

const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}">
<style>
.casco{fill:#1d2733;stroke:#5b6b7d;stroke-width:1.5}.gondola{fill:#1a232e;stroke:#5b6b7d;stroke-width:1.5}
.ala{fill:#141b23;stroke:#3a4757;stroke-width:1}.mamparo{stroke:#5b6b7d;stroke-dasharray:4 3}
.zona{fill:#3c4a5b;font:600 13px system-ui;text-anchor:middle;letter-spacing:3px}
.linea{fill:none;stroke-width:1.6;stroke-linejoin:round;opacity:.9}
.potencia{stroke:#e5484d;stroke-width:2.4}.auxiliar{stroke:#f5a524}.datos{stroke:#3e9bff;stroke-dasharray:5 2}
.refrigerante{stroke:#30c48d;stroke-width:2.2}.combustible{stroke:#b07cf7}
.cortada{stroke:#fff;stroke-dasharray:2 4;stroke-width:3}
.pieza{stroke:#0b0f14;stroke-width:1}.apagada{fill:#2a2f36!important;stroke:#e5484d;stroke-width:2}
.tocada{stroke:#f5a524;stroke-width:2}
.etq{fill:#e8eef5;font:600 9.5px system-ui;text-anchor:middle;paint-order:stroke;stroke:#0b0f14;stroke-width:3px}
.ley{fill:#c9d4e0;font:12px system-ui}
</style>
<rect width="100%" height="100%" fill="#0e141b"/>
${silueta.join('\n')}
${lineasSvg.join('\n')}
${piezasSvg.join('\n')}
${leyenda}
</svg>`;

const fab = (k) => plano.fabricantes[k].nombre;
const herr = (k) => plano.herramientas[k].nombre;
const NOMBRE_COMP = { comp_placa: 'Placa de casco', comp_bobina: 'Bobina conductora', comp_inyector: 'Inyector', comp_celda: 'Celda de energía', comp_filtro: 'Filtro' };
const fichas = (fichasPedidas.length ? fichasPedidas : ['reactor', 'motor_plasma', 'nodo_datos', 'colector_frio']).map((tipo) => {
    const t = plano.tipos[tipo];
    const donde = plano.piezas.filter((p) => p.tipo === tipo);
    const puertos = Object.entries(t.puertos).map(([k, pt]) => `<li><b style="color:${plano.redes[pt.red].color}">${plano.redes[pt.red].nombre}</b> · ${k} · ${pt.sentido}${pt.necesita && pt.sentido !== 'sale' ? ` · ${pt.necesita}` : ''}</li>`).join('');
    const kw = [...Object.entries(t.genera || {}).filter(([k]) => k === 'potencia' || k === 'auxiliar').map(([k, v]) => `genera ${v} kW (${plano.redes[k].detalle})`),
        ...Object.entries(t.consumo || {}).map(([k, v]) => `consume ${v} kW (${plano.redes[k].detalle})`)].join(' · ');
    return `<article class="ficha">
  <header><span class="fab">${fab(t.fabricante)}</span><h2>${t.nombre}</h2><span class="modelo">${t.modelo}</span></header>
  <p>${t.descripcion}</p>
  <dl><dt>Medidas</dt><dd>${t.medidas.join(' × ')} m · ${t.masa.toLocaleString('es')} kg</dd>
  <dt>Energía</dt><dd>${kw || '—'}${t.calor ? ` · ${t.calor} kW de calor` : ''}</dd>
  <dt>Prioridad</dt><dd>${t.prioridad}${t.prioridad === 0 ? ' (nunca se corta)' : ''}</dd>
  <dt>En la nave</dt><dd>${donde.length > 4
        ? `${donde.length} unidades: ${donde.slice(0, 2).map((p) => p.nombre).join(', ')}… — <i>${donde[0].acceso.por}</i>`
        : donde.map((p) => `${p.nombre} — <i>${p.acceso.por}</i>`).join('<br>')}</dd>
  <dt>Reparar</dt><dd>${herr(t.reparacion.herramienta)}, ${t.reparacion.minutos} min · ${Object.entries(t.reparacion.componentes).map(([c, n]) => `${n}× ${NOMBRE_COMP[c] || c}`).join(', ')}</dd></dl>
  <h3>Puertos</h3><ul>${puertos}</ul>
  <h3>Fallos</h3><ul>${t.fallos.map((f) => `<li><b>${f.nombre}.</b> ${f.efecto} <span class="sint">«${f.sintoma}»</span></li>`).join('')}</ul>
</article>`;
}).join('\n');

const totalM = Math.round(plano.lineas.reduce((s, l) => s + l.longitud, 0));
const html = `<!doctype html><html lang="es"><head><meta charset="utf-8"><title>Sistemas Freelancer</title>
<style>
body{margin:0;background:#0b1016;color:#dbe4ee;font:14px/1.45 system-ui;display:flex;gap:18px;padding:18px;align-items:flex-start}
.plano{flex:none}.plano h1{font-size:18px;margin:0 0 4px}.plano .sub{color:#8fa1b5;margin:0 0 10px}
.fichas{display:grid;grid-template-columns:1fr 1fr;gap:14px;max-width:900px}
.ficha{background:#121a23;border:1px solid #243243;border-radius:10px;padding:12px 14px}
.ficha header{border-bottom:1px solid #243243;padding-bottom:6px;margin-bottom:6px}
.ficha h2{font-size:16px;margin:2px 0}.fab{color:#8fa1b5;font-size:11px;text-transform:uppercase;letter-spacing:1px}
.modelo{color:#f5a524;font-weight:600}.ficha p{margin:6px 0;color:#c2cfdc}
dl{display:grid;grid-template-columns:80px 1fr;gap:3px 8px;margin:6px 0}dt{color:#8fa1b5}dd{margin:0}
h3{font-size:12px;text-transform:uppercase;letter-spacing:1px;color:#8fa1b5;margin:8px 0 2px}
ul{margin:0;padding-left:16px}.sint{color:#8fa1b5;font-style:italic}
</style></head><body>
<section class="plano"><h1>Freelancer MAX · sistemas de a bordo</h1>
<p class="sub">${plano.piezas.length} piezas · ${plano.lineas.length} líneas · ${totalM} m de cable y tubería · reactor al ${Math.round(100 * r.balance.potencia.demanda / Math.max(1, r.balance.potencia.genera))} % ${opt('--roto').length || opt('--corta').length ? '· AVERÍA: ' + [...opt('--roto'), ...opt('--corta')].join(', ') : ''}</p>
${svg}</section>
<section class="fichas">${fichas}</section>
</body></html>`;

fs.writeFileSync(salida, html);
console.log('Escrito', salida);
