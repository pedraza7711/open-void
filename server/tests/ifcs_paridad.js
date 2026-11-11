/**
 * PARIDAD DEL IFCS ENTRE SERVIDOR Y CLIENTE (lado servidor)
 *
 *     node server/tests/ifcs_paridad.js
 *     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --script tests/ifcs_paridad.gd
 *
 * Vuela 30 s con mandos al azar (sembrados), con gravedad inclinada, aire,
 * carga, cambios de modo, acoplado/desacoplado, crucero, G-safe apagado,
 * postcombustion y freno, y el perfil del crucero, y escribe cada paso en
 * client/tests/_ifcs_paridad.json. El banco de Godot repite el MISMO vuelo
 * con client/scripts/IFCS.gd y compara estado a estado.
 */
const fs = require('fs');
const path = require('path');
const I = require('../ifcs.js');
const Naves = require('../naves.js');

const perfil = I.perfilDe(Naves.def('crucero').vuelo);
// Desde el paso DESDE_DANOS se vuela con daños de los sistemas de a bordo
// (conDanos / con_danos): las dos copias tienen que seguir igual.
// Con el motor de estribor flojo (centro de empuje 2,3 m a babor) y la
// gondola de babor tocada (sustenta menos): la nave guiña y alabea sola. Y 240 kg de
// viajeros en la ventanilla de babor (cm, fase 4 de pasajeros).
const DANOS = { ade: 0.52, atr: 0.8, lat: 0.67, arr: 0.9, aba: 0.75, cab: 0.6, gui: 0.87, ala: 0.674, post: 0.5,
    mx: -2.31, alaB: 0.81, alaE: 1, cm: 0.24 };
const DESDE_DANOS = 1200;
const perfilDanado = I.conDanos(perfil, DANOS);
let s = 20240917;
const rnd = () => { s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648; };
const eje = () => { const v = rnd() * 2 - 1; return Math.abs(v) < 0.2 ? 0 : v; };

const e = I.estadoNuevo(100, 7300, -50, 0.6, 0.0, 0.8, 0, 1, 0);
// Con algo de hielo desde el principio (20/10/2026: hielo en el casco).
e.hielo = 0.3;
const cfg = I.configNueva();
const pasos = [];
// Cerca del suelo, para que tambien entre la asistencia de proximidad. Con
// viento, rafagas y el reloj (20/10/2026: el vuelo en el aire).
const T0 = 1792000000.25;
const env = { gx: 0.8, gy: -9.3, gz: 1.1, densidad: 0.7, carga: 0.35, alt: 40,
    vientoX: 6.5, vientoY: -0.4, vientoZ: 3.2, rafaga: 1.9, cx: 120, cy: -7000, cz: 35, t: T0 };
let m = null;
for (let i = 0; i < 30 * 60; i++) {
    env.t = T0 + i * I.PASO;
    // Realista la primera mitad y asistido la segunda (con un tramo
    // realista mas al final); el resto de ordenes, como siempre.
    cfg.asistido = (i >= 900 && i < 1650);
    // Crucero rapido a ratos, para que vuele como un avion (perdida incluida).
    if (i === 420) { e.vx = 90; e.vy = 4; e.vz = 120; }
    if (i % 12 === 0) {
        m = {
            cabeceo: eje(), guinada: eje(), alabeo: eje(),
            adelante: eje(), lateral: eje(), vertical: eje(),
            boost: rnd() > 0.7, freno: rnd() > 0.93,
        };
    }
    if (i === 300) cfg.desacoplado = true;
    if (i === 600) { cfg.desacoplado = false; cfg.modo = 'nav'; }
    if (i === 800) { cfg.crucero = true; cfg.nivelar = true; }
    if (i === 1500) cfg.nivelar = false;
    if (i === 1000) { cfg.crucero = false; cfg.gsafe = false; cfg.modo = 'precision'; }
    if (i === 1300) { cfg.modo = 'scm'; cfg.limitador = 70; }
    // La altura sobre el suelo sube y baja entre 2 y 40 m (efecto suelo) y el
    // frio va y viene (hielo: se forma y se funde); a ratos fuera del aire.
    env.alt = 2 + 38 * (0.5 + 0.5 * Math.sin(i * 0.013));
    env.frio = (i >= 200 && i < 1100) ? 0.9 : (i >= 1400 ? 0.6 : 0.1);
    env.humedad = i < 700 ? 0.8 : 0.3;
    env.densidad = (i >= 1700 && i < 1740) ? 0 : 0.7;
    // Modo combate a ratos (torretas.js), en realista y en asistido.
    env.combate = ((i >= 500 && i < 820) || (i >= 1100 && i < 1250)) ? 1 : 0;
    const t = {};
    I.paso(e, m, cfg, i >= DESDE_DANOS ? perfilDanado : perfil, env, I.PASO, t);
    pasos.push({
        m: Object.assign({}, m),
        env: { alt: env.alt, frio: env.frio, humedad: env.humedad, densidad: env.densidad, combate: env.combate },
        cfg: Object.assign({}, cfg),
        e: Object.assign({}, e),
        t: { gVer: t.gVer, empAde: t.empAde, tope: t.tope, alfa: t.alfa, beta: t.beta, perdida: t.perdida, aero: t.aero,
            hielo: t.hielo, suelo: t.suelo, avGui: t.avGui, avAla: t.avAla },
    });
}
let maxAero = 0, maxPerd = 0, maxHielo = 0, minHielo = 1, maxSuelo = 0, maxGui = 0, maxAla = 0;
for (const x of pasos) {
    maxAero = Math.max(maxAero, x.t.aero); maxPerd = Math.max(maxPerd, x.t.perdida);
    maxHielo = Math.max(maxHielo, x.t.hielo); minHielo = Math.min(minHielo, x.t.hielo);
    maxSuelo = Math.max(maxSuelo, x.t.suelo); maxGui = Math.max(maxGui, Math.abs(x.t.avGui)); maxAla = Math.max(maxAla, Math.abs(x.t.avAla));
}
console.log(`vuelo como avion hasta ${maxAero.toFixed(2)}, perdida hasta ${maxPerd.toFixed(2)}`);
console.log(`hielo entre ${minHielo.toFixed(3)} y ${maxHielo.toFixed(3)}, efecto suelo hasta ${maxSuelo.toFixed(2)}, averias: guiñada ${maxGui.toFixed(2)} y alabeo ${maxAla.toFixed(2)} °/s²`);
const salida = path.join(__dirname, '..', '..', 'client', 'tests', '_ifcs_paridad.json');
fs.writeFileSync(salida, JSON.stringify({ perfil, danos: DANOS, desdeDanos: DESDE_DANOS, perfilDanado, env, t0: T0, saltoVel: 420, inicio: Object.assign(I.estadoNuevo(100, 7300, -50, 0.6, 0.0, 0.8, 0, 1, 0), { hielo: 0.3 }), pasos }));
console.log(`${pasos.length} pasos en ${salida}; final: pos (${e.px.toFixed(3)}, ${e.py.toFixed(3)}, ${e.pz.toFixed(3)}) v ${Math.hypot(e.vx, e.vy, e.vz).toFixed(3)} estres ${e.estres.toFixed(3)}`);
