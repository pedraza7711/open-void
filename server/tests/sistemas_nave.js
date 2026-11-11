// LOS SISTEMAS DE LA NAVE (server/sistemas_nave/): el grafo de piezas, cables y tuberias
//
//     node server/tests/sistemas_nave.js
//
// Tres promesas: el PLANO es coherente con la nave de verdad (cada pieza en
// su sitio, cada puerto con su red, cada ficha completa); con la nave SANA
// todo sale a 1 y sobra energia en el peor caso; y cuando algo se rompe, se
// apaga lo que tiene que apagarse y NADA MAS.
const S = require('../sistemas_nave');
const Modulos = require('../modulos');
const Taller = require('../taller');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}
const { CATALOGO, REDES, HERRAMIENTAS, FABRICANTES, PLANO, COMPILADO } = S;
const TODOS = { colector: 1, red: 1, sifon: 1, frio: 1, contencion: 1 };
const peor = { curvatura: true, disparando: true, minando: true };
const resuelve = (estado, opc = {}) => S.resuelve(estado, Object.assign({ modulos: TODOS }, opc));
const corta = (...ids) => ({ salud: {}, lineas: Object.fromEntries(ids.map((id) => [id, 'cortada'])) });
const rompe = (...ids) => ({ salud: Object.fromEntries(ids.map((id) => [id, 0])), lineas: {} });
const apagadas = (r) => Object.entries(r.piezas).filter(([, e]) => !e.op).map(([id]) => id).sort();

console.log('--- Las fichas: cada pieza bien diseñada');
{
    const comps = new Set(Object.keys(Taller.PLANOS || {}).filter((k) => k.startsWith('comp_')));
    const prohibidas = /star ?citizen|\bmisc\b|aegis|drake|anvil|crusader|kessel|jedi|sith|wookie|imperio galáctico/i;
    let malas = [];
    for (const [id, t] of Object.entries(CATALOGO)) {
        const p = [];
        if (!t.nombre || !t.modelo) p.push('nombre/modelo');
        if (!FABRICANTES[t.fabricante]) p.push('fabricante');
        if (!t.descripcion || t.descripcion.length < 80) p.push('descripcion corta');
        if (!Array.isArray(t.medidas) || t.medidas.length !== 3 || t.medidas.some((x) => !(x > 0))) p.push('medidas');
        if (!(t.masa > 0)) p.push('masa');
        if (!t.puertos || !Object.keys(t.puertos).length) p.push('puertos');
        for (const [k, pt] of Object.entries(t.puertos || {})) {
            if (!REDES[pt.red]) p.push(`puerto ${k}: red`);
            if (pt.sentido !== 'sale' && !['si', 'rendimiento', 'funcion', 'arranque', 'no'].includes(pt.necesita)) p.push(`puerto ${k}: necesita`);
            if (pt.necesita === 'rendimiento' && !(pt.sin > 0 && pt.sin < 1)) p.push(`puerto ${k}: sin`);
        }
        if (!HERRAMIENTAS[t.reparacion && t.reparacion.herramienta]) p.push('herramienta');
        if (!(t.reparacion && t.reparacion.minutos > 0)) p.push('minutos');
        for (const c of Object.keys((t.reparacion && t.reparacion.componentes) || {})) if (comps.size && !comps.has(c)) p.push(`componente ${c}`);
        if (!Array.isArray(t.fallos) || !t.fallos.length) p.push('fallos');
        for (const f of t.fallos || []) if (!f.id || !f.nombre || !f.efecto || !f.sintoma) p.push(`fallo ${f.id || '?'}`);
        if (prohibidas.test(JSON.stringify(t))) p.push('nombre de franquicia');
        if (!Number.isInteger(t.prioridad) || t.prioridad < 0) p.push('prioridad');
        if (p.length) malas.push(`${id}: ${p.join(', ')}`);
    }
    comprueba(`las ${Object.keys(CATALOGO).length} fichas estan completas`, !malas.length, malas.join(' | '));
    const sinUsar = Object.keys(CATALOGO).filter((t) => !PLANO.PIEZAS.some((p) => p.tipo === t));
    comprueba('no sobra ningun tipo sin usar en el plano', !sinUsar.length, sinUsar.join(', '));
    for (const red of Object.values(REDES)) {
        if (!HERRAMIENTAS[red.reparacion.herramienta]) malas.push(red.id);
    }
    comprueba('cada red sabe repararse', Object.values(REDES).every((r) => HERRAMIENTAS[r.reparacion.herramienta] && r.calibre));
    comprueba('ningun nombre de franquicia en redes ni fabricantes', !prohibidas.test(JSON.stringify([REDES, FABRICANTES, PLANO.ZONAS])));
}

console.log('--- El plano: cada pieza en su sitio de la Freelancer');
{
    const ids = PLANO.PIEZAS.map((p) => p.id);
    comprueba('ids de pieza unicos', new Set(ids).size === ids.length);
    comprueba('todas las piezas compilan', COMPILADO.piezas.size === PLANO.PIEZAS.length, `${COMPILADO.piezas.size}/${PLANO.PIEZAS.length}`);
    const fuera = [];
    for (const p of PLANO.PIEZAS) {
        const z = PLANO.ZONAS[p.zona];
        if (!z) { fuera.push(`${p.id}: zona ${p.zona}`); continue; }
        const [mn, mx] = z.caja;
        if (p.pos.some((v, i) => v < mn[i] - 0.05 || v > mx[i] + 0.05)) fuera.push(`${p.id} fuera de ${p.zona}`);
        if (!p.acceso || !p.acceso.desde || !p.acceso.por || !Array.isArray(p.acceso.punto)) fuera.push(`${p.id}: acceso`);
    }
    comprueba('cada pieza cae dentro de su zona y dice por donde se llega', !fuera.length, fuera.join(' | '));
    const mods = PLANO.PIEZAS.filter((p) => p.modulo || p.requiereModulo)
        .filter((p) => !Modulos.def(p.modulo || p.requiereModulo)).map((p) => p.id);
    comprueba('los modulos que citan existen en modulos.js', !mods.length, mods.join(', '));
    // Las piezas solidas no se pisan entre ellas (las cajas del plano, con un margen).
    const solapes = [];
    const caja = (p) => {
        const [mn, mx] = S.cajaDe(p);
        return [mn.map((v) => v + 0.02), mx.map((v) => v - 0.02)];
    };
    const ps = PLANO.PIEZAS.filter((p) => p.tipo !== 'rcs');
    for (let i = 0; i < ps.length; i++) {
        for (let j = i + 1; j < ps.length; j++) {
            const [a0, a1] = caja(ps[i]), [b0, b1] = caja(ps[j]);
            if ([0, 1, 2].every((k) => a0[k] < b1[k] && b0[k] < a1[k])) solapes.push(`${ps[i].id}/${ps[j].id}`);
        }
    }
    comprueba('ninguna pieza se mete dentro de otra', !solapes.length, solapes.join(' '));
}

console.log('--- El casco: ninguna pieza de dentro lo atraviesa');
{
    // La seccion del casco en una y cualquiera, interpolando entre las del generador.
    const secc = PLANO.CASCO.secciones;
    const seccion = (y) => {
        if (y >= secc[0][0]) return secc[0];
        for (let i = 1; i < secc.length; i++) {
            const a = secc[i - 1], b = secc[i];
            if (y >= b[0]) { const t = (a[0] - y) / (a[0] - b[0]); return a.map((v, k) => v + (b[k] - v) * t); }
        }
        return secc[secc.length - 1];
    };
    const fuera = [];
    for (const p of PLANO.PIEZAS) {
        if (!['habitaculo', 'bodega'].includes(p.zona)) continue;
        const [mn, mx] = S.cajaDe(p);
        let mal = null;
        for (const y of [mn[1], mx[1]]) {
            const [, ancho, arriba, abajo, zc, n] = seccion(y);
            for (const x of [mn[0], mx[0]]) {
                for (const z of [mn[2], mx[2]]) {
                    const h = z >= zc ? arriba : abajo;
                    if (Math.pow(Math.abs(x) / ancho, n) + Math.pow(Math.abs(z - zc) / h, n) > 1) mal = `x ${x.toFixed(2)}, y ${y.toFixed(2)}, z ${z.toFixed(2)}`;
                }
            }
        }
        if (mal) fuera.push(`${p.id} (${mal})`);
    }
    comprueba('todas caben dentro de la seccion del casco', !fuera.length, fuera.join(' | '));
    const asoman = PLANO.PIEZAS.filter((p) => PLANO.SUELOS[p.zona] !== undefined && p.pos[2] < PLANO.SUELOS[p.zona]
        && S.cajaDe(p)[1][2] > PLANO.SUELOS[p.zona] + 1e-3).map((p) => p.id);
    comprueba('lo que va bajo el suelo no asoma por encima', !asoman.length, asoman.join(', '));
    const B = PLANO.PISO_BAHIAS;
    const flotan = [];
    for (const p of PLANO.PIEZAS) {
        const [mn, mx] = S.cajaDe(p);
        const enBahia = Math.abs(p.pos[0]) > B.x[0] && Math.abs(p.pos[0]) < B.x[1] + 0.3 && p.pos[1] > B.y[0] && p.pos[1] < B.y[1];
        if (!enBahia || p.zona !== 'habitaculo') continue;
        const apoyada = Math.abs(mn[2] - B.z) < 0.02 || PLANO.PIEZAS.some((q) => q !== p && (() => {
            const [qn, qx] = S.cajaDe(q);
            return Math.abs(mn[2] - qx[2]) < 0.1 && qn[0] < mx[0] && qx[0] > mn[0] && qn[1] < mx[1] && qx[1] > mn[1];
        })());
        if (!apoyada) flotan.push(`${p.id} (base ${mn[2].toFixed(2)})`);
    }
    comprueba('lo de las bahias se apoya en su piso tecnico o encima de otra pieza', !flotan.length, flotan.join(', '));
}

console.log('--- La bodega: nada pisa la estiba ni la refineria');
{
    // bodegas.json esta en coordenadas del interior (Godot): x hacia proa desde
    // el umbral de la rampa, z a estribor. Del generador: x_int = y + 17,3; z_int = x.
    const B = require('../bodegas.json').clases.scout.carga;
    const SUELO = 1.45;
    const aInt = (p) => [p[1] + 17.3, p[0]];
    const enPlanta = (q, r) => q[0] > r[0] && q[0] < r[1] && q[1] > r[2] && q[1] < r[3];
    const pisa = [], tapados = [];
    for (const p of PLANO.PIEZAS) {
        const [mn, mx] = S.cajaDe(p);
        const a = aInt(mn), b = aInt(mx);
        const planta = [Math.min(a[0], b[0]), Math.max(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[1], b[1])];
        for (const z of B.zonas) {
            const solapa = planta[0] < z.r[1] && planta[1] > z.r[0] && planta[2] < z.r[3] && planta[3] > z.r[2];
            if (solapa && mn[2] < SUELO + z.alto && mx[2] > SUELO) pisa.push(`${p.id} en ${z.tipo}`);
        }
        const m = B.refineria.maquina;
        if (planta[0] < m[1] && planta[1] > m[0] && planta[2] < m[3] && planta[3] > m[2] && mn[2] < SUELO + 2.5 && mx[2] > SUELO) pisa.push(`${p.id} en la refineria`);
        if (p.acceso.desde === 'bodega') {
            const q = aInt(p.acceso.punto);
            if (enPlanta(q, m)) pisa.push(`acceso de ${p.id} en la refineria`);
            if (B.zonas.some((z) => enPlanta(q, z.r))) tapados.push(p.id);
        }
    }
    comprueba('ninguna pieza ocupa sitio de estiba ni de la refineria, ni se llega a ella por la refineria', !pisa.length, pisa.join(' | '));
    // Decidido el 9-10-2026: los registros se quedan tras la estiba; si una caja
    // tapa uno, se aparta. Aqui solo se cuentan.
    console.log(`       (registros tras la estiba, se aparta la carga para llegar: ${tapados.join(', ')})`);
}

console.log('--- Las lineas: cada cable a su puerto y por su camino');
{
    comprueba('todas las lineas compilan', COMPILADO.lineas.length === PLANO.LINEAS.length, `${COMPILADO.lineas.length}/${PLANO.LINEAS.length}`);
    const lids = PLANO.LINEAS.map((l) => l.id);
    comprueba('ids de linea unicos', new Set(lids).size === lids.length);
    const malas = [];
    for (const l of COMPILADO.lineas) {
        const pa = COMPILADO.piezas.get(l.pa.pieza).def.puertos[l.pa.puerto];
        const pb = COMPILADO.piezas.get(l.pb.pieza).def.puertos[l.pb.puerto];
        if (pa.red !== l.red || pb.red !== l.red) malas.push(`${l.id}: red`);
        if (pa.sentido === 'entra' && pb.sentido === 'entra') malas.push(`${l.id}: dos entradas`);
        if (pa.sentido === 'sale' && pb.sentido === 'sale') malas.push(`${l.id}: dos salidas`);
        if (l.por.some((k) => !PLANO.PASOS[k])) malas.push(`${l.id}: paso desconocido`);
        if (!(l.longitud > 0.2 && l.longitud < 60)) malas.push(`${l.id}: ${l.longitud.toFixed(1)} m`);
    }
    comprueba('red de los dos puertos, sentido y pasos correctos', !malas.length, malas.join(' | '));
    // Cada puerto imprescindible tiene al menos un cable (con todos los modulos).
    const sueltos = [];
    for (const [id, p] of COMPILADO.piezas) {
        for (const [k, pt] of Object.entries(p.def.puertos)) {
            if (!['si', 'arranque', 'rendimiento', 'funcion'].includes(pt.necesita) && pt.sentido !== 'sale') continue;
            const usado = COMPILADO.lineas.some((l) => (l.pa.pieza === id && l.pa.puerto === k) || (l.pb.pieza === id && l.pb.puerto === k));
            if (!usado) sueltos.push(`${id}.${k}`);
        }
    }
    comprueba('ningun puerto que importe queda sin cable', !sueltos.length, sueltos.join(', '));
    const total = COMPILADO.lineas.reduce((s, l) => s + l.longitud, 0);
    comprueba('la nave lleva entre 800 y 3000 m de cable y tuberia', total > 800 && total < 3000, `${Math.round(total)} m`);
    const ejes = COMPILADO.lineas.every((l) => l.recorrido.every((p, i) => i === 0
        || [0, 1, 2].filter((k) => Math.abs(p[k] - l.recorrido[i - 1][k]) > 1e-6).length <= 1));
    comprueba('todos los tramos van por los ejes, como una canalizacion', ejes);
    // Lo que cruza el aire de una sala, sin contar el primer y el ultimo metro
    // (una pieza que esta en la sala, como el cuadro, tiene que salir de ella).
    const alAire = [];
    for (const l of COMPILADO.lineas) {
        let m = 0, recorrido = 0;
        for (let i = 1; i < l.recorrido.length; i++) {
            const a = l.recorrido[i - 1], b = l.recorrido[i];
            const L = Math.hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]);
            // Solo la parte del tramo que queda a mas de un metro de los dos extremos.
            const t0 = Math.max(0, (1.0 - recorrido) / L), t1 = Math.min(1, (l.longitud - 1.0 - recorrido) / L);
            if (L > 0 && t1 > t0) {
                const p = (t) => a.map((v, k) => v + (b[k] - v) * t);
                m += S.aireDeTramo(p(t0), p(t1), PLANO.AIRE);
            }
            recorrido += L;
        }
        if (m > 0.05) alAire.push(`${l.id} ${m.toFixed(1)} m`);
    }
    comprueba('ningun cable cruza el aire de una sala', !alAire.length, alAire.join(' | '));
}

console.log('--- Las piezas en 3D');
{
    // naves/sistemas/generar_piezas.py modela cada tipo (CONSTRUIR) y exporta su glb.
    const fs = require('fs');
    const path = require('path');
    const RAIZ = path.join(__dirname, '..', '..');
    const src = fs.readFileSync(path.join(RAIZ, 'naves', 'sistemas', 'generar_piezas.py'), 'utf8');
    const m = src.match(/CONSTRUIR = \{([^}]*)\}/);
    const modelados = m ? [...m[1].matchAll(/"(\w+)"\s*:/g)].map((x) => x[1]) : [];
    const faltan = Object.keys(CATALOGO).filter((t) => !modelados.includes(t));
    comprueba(`los ${Object.keys(CATALOGO).length} tipos tienen modelo en el generador`, !faltan.length, faltan.join(', '));
    const sinGlb = Object.keys(CATALOGO).filter((t) => !fs.existsSync(path.join(RAIZ, 'client', 'assets', 'naves', 'sistemas', `${t}.glb`)));
    comprueba('y su glb exportado para el juego', !sinGlb.length, sinGlb.join(', '));
}

console.log('--- La nave sana');
{
    const r = resuelve({});
    comprueba('todo funciona al 100 %', apagadas(r).length === 0 && Object.values(r.piezas).every((e) => e.rend === 1 && !e.falta),
        apagadas(r).join(', '));
    const fx = r.fx;
    const unos = (o) => Object.values(o).every((v) => v === 1 || v === undefined || (typeof v === 'object' && unos(v)));
    comprueba('todos los factores a 1', unos(Object.assign({}, fx, { control: {}, empuje: {} })) && fx.control.canales === 2 && fx.control.acoplado
        && fx.empuje.mx === 0 && fx.empuje.alaB === 1 && fx.empuje.alaE === 1, JSON.stringify(fx));
    comprueba('ningun eje se queda sin toberas', Object.values(fx.ejes).every((v) => v === 1));
    const p = resuelve({}, { uso: peor });
    comprueba('en el peor caso (curvatura, disparando, minando, todos los modulos) no se corta nada',
        !Object.values(p.piezas).some((e) => e.recortada), `${p.balance.potencia.demanda}/${p.balance.potencia.genera} kW`);
    const vuelo = S.resuelve({}, { modulos: {} });
    const carga = vuelo.balance.potencia.demanda / vuelo.balance.potencia.genera;
    comprueba('volando normal, el reactor va entre el 50 y el 80 %', carga > 0.5 && carga < 0.8, `${Math.round(carga * 100)} %`);
    comprueba('una sola isla de potencia y una de servicio', vuelo.balance.potencia.islas.length === 1 && vuelo.balance.auxiliar.islas.length === 1);
    comprueba('sin modulos, sus piezas no existen', vuelo.fx.modulos.colector === undefined && !vuelo.piezas.colector);
    comprueba('con modulos, existen y funcionan', r.fx.modulos.colector === 1 && r.fx.modulos.frio === 1);
}

console.log('--- Posada con los motores apagados');
{
    const r = resuelve({}, { reactor: false, enMarcha: [] });
    comprueba('el reactor queda en espera', r.piezas.reactor.espera && r.balance.potencia.genera === 0);
    comprueba('la bateria aguanta todo el servicio sin cortar nada', !Object.values(r.piezas).some((e) => e.recortada),
        `${r.balance.auxiliar.demanda}/${r.balance.auxiliar.genera} kW`);
    comprueba('avionica, radio y soporte vital siguen', r.piezas.fcc_a.op && r.piezas.comunicaciones.op && r.piezas.soporte_vital.op);
    comprueba('motores y escudo sin corriente', !r.piezas.motor_1.op && r.fx.escudo === 0 && r.fx.ejes.avance === 0);
    const e = resuelve({}, { reactor: true, enMarcha: [] });
    comprueba('al encender, la bateria arranca el reactor', e.piezas.reactor.op && e.fx.ejes.avance === 1);
    const sinBat = resuelve(rompe('bateria'), { reactor: true, enMarcha: [] });
    comprueba('sin bateria no arranca', !sinBat.piezas.reactor.op || sinBat.balance.potencia.genera === 0);
    const enVuelo = resuelve(rompe('bateria'), { enMarcha: ['reactor'] });
    comprueba('pero en marcha, perder la bateria no lo para', enVuelo.balance.potencia.genera === 4800 && enVuelo.fx.ejes.avance === 1);
}

console.log('--- Redundancias de fabrica');
{
    const a = resuelve(corta('reactor.bus_a~cuadro.ent_a'));
    comprueba('sin la alimentacion A, la B lo lleva todo', apagadas(a).length === 0);
    const ab = resuelve(corta('reactor.bus_a~cuadro.ent_a', 'reactor.bus_b~cuadro.ent_b'));
    comprueba('sin las dos: apagon de potencia', ab.balance.potencia.genera === 0 || ab.fx.ejes.avance === 0);
    comprueba('...pero la bateria mantiene la avionica', ab.fx.control.canales === 2 && ab.piezas.soporte_vital.op && ab.fx.cabina === 1);
    const fa = resuelve(rompe('fcc_a'));
    comprueba('sin el canal A vuela igual (queda el B)', fa.fx.control.canales === 1 && Object.values(fa.fx.ejes).every((v) => v === 1));
    comprueba('...y las pantallas siguen (llegan por el nodo de proa)', fa.fx.cabina === 1);
    const fab = resuelve(rompe('fcc_a', 'fcc_b'));
    comprueba('sin los dos canales no hay control de vuelo', fab.fx.control.canales === 0 && Object.values(fab.fx.ejes).every((v) => v === 0));
    const bomba = resuelve(rompe('bomba_frio_b'));
    comprueba('con una sola bomba todo sigue refrigerado', apagadas(bomba).join() === 'bomba_frio_b' && !Object.values(bomba.piezas).some((e) => e.falta && e.falta.includes('refrigerante')));
    const s1 = resuelve(corta('escudo_gen.frio~radiador_b.circ'));
    comprueba('sin la tuberia al radiador de babor, el ramal tira del de estribor', !s1.piezas.escudo_gen.falta && !s1.piezas.curvatura.falta);
    comprueba('...pero sus motores, colgados de ese radiador, se quedan sin bomba', s1.piezas.motor_1.rend === 0.6);
    const s2 = resuelve(corta('colector_frio.circ~curvatura.frio'));
    comprueba('sin el ramal de babor, todo lo suyo se queda sin enfriar',
        s2.piezas.escudo_gen.falta && s2.piezas.escudo_gen.falta.includes('refrigerante') && s2.piezas.escudo_gen.rend === 0.6);
    comprueba('...y los motores de babor tambien (su radiador ya no tiene bomba)', s2.piezas.motor_1.rend === 0.6 && s2.piezas.motor_3.rend === 1);
}

console.log('--- Averias que se notan en el vuelo');
{
    const g = resuelve(corta('nodo_proa.datos~nodo_gb.datos'));
    comprueba('sin datos a la gondola de babor, sus motores se apagan', !g.piezas.motor_1.op && !g.piezas.motor_2.op && g.piezas.motor_3.op);
    comprueba('...el avance cae a la mitad (quedan los racimos de popa)', g.fx.ejes.avance > 0.45 && g.fx.ejes.avance < 0.55, g.fx.ejes.avance);
    comprueba('...la postcombustion tambien', g.fx.postcombustion === 0.5);
    comprueba('...y se alabea peor hacia un lado que hacia el otro', g.fx.ejes.alabeo_estribor !== 1 && g.fx.ejes.alabeo_babor !== 1,
        `estribor ${g.fx.ejes.alabeo_estribor}, babor ${g.fx.ejes.alabeo_babor}`);
    const r1 = resuelve(rompe('rcs_casco_b_proa_alto', 'rcs_casco_b_proa_bajo'));
    comprueba('sin los racimos de proa de babor, la guiñada queda coja', r1.fx.ejes.guinada_estribor < 1 && r1.fx.ejes.guinada_babor === 1,
        `estribor ${r1.fx.ejes.guinada_estribor}, babor ${r1.fx.ejes.guinada_babor}`);
    const imu = resuelve(rompe('imu'));
    comprueba('sin la unidad inercial no hay vuelo acoplado', !imu.fx.control.acoplado && imu.fx.control.canales === 2);
    const comb = resuelve(rompe('bomba_comb_b'));
    comprueba('sin la bomba de combustible de babor: media postcombustion', comb.fx.postcombustion === 0.5 && comb.piezas.motor_1.op);
    comprueba('...y el salto sigue (le llega por la de estribor)', comb.fx.salto === 1);
    const comb2 = resuelve(rompe('bomba_comb_b', 'bomba_comb_e'));
    comprueba('sin las dos: ni postcombustion ni salto', comb2.fx.postcombustion === 0 && comb2.fx.salto === 0);
    const em = resuelve(rompe('emisor_dorsal'));
    comprueba('con un solo emisor, medio escudo', em.fx.escudo === 0.5);
    const rx = resuelve(rompe('salto'));
    comprueba('un impulsor de salto reventado no deja sin refrigerar al reactor ni al condensador', rx.piezas.reactor.rend === 1 && !rx.piezas.condensador.falta);
    const rl = resuelve(corta('colector_frio.circ~reactor.frio'));
    comprueba('sin la linea directa, el reactor se enfria por el anillo de estribor', rl.piezas.reactor.rend === 1);
    const cond = resuelve(rompe('condensador'));
    comprueba('sin condensador no hay armas ni drones', Object.values(cond.fx.armas).every((v) => v === 0) && cond.fx.mineria === 0);
    comprueba('...pero se sigue volando y con escudo', cond.fx.ejes.avance === 1 && cond.fx.escudo === 1);
    const np = resuelve(rompe('nodo_popa'));
    comprueba('sin el nodo de popa caen radar, radio, torreta e impulsores',
        np.fx.radarPopa === 0 && np.fx.comunicaciones === 0 && np.fx.armas.torreta === 0 && np.fx.curvatura === 0 && np.fx.salto === 0);
    comprueba('...y los racimos de popa del casco (sus reles no tienen servicio)', !np.piezas.rcs_casco_b_popa_alto.op && np.fx.ejes.guinada_babor < 1);
    const cu = resuelve(rompe('cuadro'));
    comprueba('sin el cuadro, la nave se queda a oscuras', cu.fx.control.canales === 0 && cu.fx.ejes.avance === 0 && cu.fx.soporteVital === 0);
}

console.log('--- Sin refrigeracion: el cuadro corta por prioridad');
{
    const r = resuelve(rompe('bomba_frio_b', 'bomba_frio_e'), { modulos: {} });
    comprueba('el reactor baja al 60 %', r.piezas.reactor.rend === 0.6 && r.balance.potencia.genera === 2880);
    const cortadas = Object.entries(r.piezas).filter(([, e]) => e.recortada).map(([id]) => id);
    comprueba('se cortan piezas para que llegue', cortadas.length > 0 && r.balance.potencia.demanda <= r.balance.potencia.genera,
        `${cortadas.join(', ')} · ${r.balance.potencia.demanda}/${r.balance.potencia.genera}`);
    const prios = cortadas.map((id) => CATALOGO[COMPILADO.piezas.get(id).tipo].prioridad);
    comprueba('nunca se corta lo vital (prioridad 0-2)', prios.every((p) => p >= 3), prios.join(','));
    comprueba('el escudo y los racimos aguantan', r.fx.escudo > 0 && r.fx.ejes.guinada_babor > 0);
    comprueba('las armas caen antes que los motores', r.fx.armas.torreta === 0 || r.fx.ejes.avance === 1);
}

console.log('--- Estado guardado');
{
    const l = S.limpia({ salud: { reactor: 0.42, motor_1: 1, inventada: 0.1, imu: -3 }, lineas: { 'reactor.bus_a~cuadro.ent_a': 'cortada', nada: 'cortada', 'cuadro.barras~salto.pot': 'rara' } });
    comprueba('limpia guarda solo lo roto y lo que existe', JSON.stringify(l) === JSON.stringify({ salud: { reactor: 0.42, imu: 0 }, lineas: { 'reactor.bus_a~cuadro.ent_a': 'cortada' } }), JSON.stringify(l));
    comprueba('una ficha vieja (sin sistemas) entra sana', JSON.stringify(S.limpia(undefined)) === '{"salud":{},"lineas":{}}');
    const ship = { modulos: {}, enginesOn: true };
    const r0 = S.de(ship);
    comprueba('una nave sin campo lo recibe al resolverse', ship.sistemas && Object.keys(ship.sistemas.salud).length === 0);
    comprueba('la segunda vez sale de la cache', S.de(S.de(ship) && ship) === S.de(ship));
    S.ponSalud(ship, 'motor_4', 0);
    comprueba('al romper una pieza se recalcula', S.de(ship) !== r0 && !S.de(ship).piezas.motor_4.op);
    comprueba('la cache no se guarda en la ficha', !Object.keys(ship).includes('_sistemasCache') && JSON.stringify(ship).indexOf('Cache') < 0);
    S.ponLinea(ship, 'reactor.bus_a~cuadro.ent_a', 'fuga');
    const rf = S.de(ship);
    comprueba('una linea con fuga sigue conduciendo y se informa', rf.balance.potencia.genera === 4800 && rf.lineas['reactor.bus_a~cuadro.ent_a'] === 'fuga');
    comprueba('ids desconocidos se rechazan', !S.ponSalud(ship, 'nada', 0) && !S.ponLinea(ship, 'nada', 'cortada') && !S.ponLinea(ship, 'reactor.bus_a~cuadro.ent_a', 'rara'));
    S.reparaTodo(ship);
    comprueba('reparar todo deja la nave como nueva', apagadas(S.de(ship)).length === 0);
    const pc = S.paraCliente(ship);
    comprueba('lo que va al cliente es corto', JSON.stringify(pc).length < 6000, `${JSON.stringify(pc).length} B`);
    const plano = JSON.stringify(S.planoParaCliente());
    comprueba('el plano para el cliente se serializa y no es enorme', plano.length < 150000, `${Math.round(plano.length / 1024)} KB`);
}

console.log('--- Fase 2: lo que nota el vuelo');
{
    const I = require('../ifcs.js');
    const nave = () => ({ modulos: {}, enginesOn: true, x: 0, y: 0, z: 0, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    const n = nave();
    comprueba('una nave sana no manda daños al IFCS', S.fxIFCS(n) === null);
    S.ponSalud(n, 'motor_1', 0); S.ponSalud(n, 'motor_2', 0);
    const d = S.fxIFCS(n);
    comprueba('sin los dos motores de babor, el avance cae a la mitad', d && d.ade > 0.45 && d.ade < 0.55 && d.post === 0.5, JSON.stringify(d));
    const p0 = I.perfilDe({}), p1 = I.conDanos(p0, d);
    comprueba('...y el perfil del IFCS empuja eso', Math.abs(p1.acel.adelante - p0.acel.adelante * d.ade) < 1e-9 && p1.boost < p0.boost);
    comprueba('el perfil sano no se toca', I.conDanos(p0, null) === p0);
    const n2 = nave(); S.ponSalud(n2, 'imu', 0);
    comprueba('sin unidad inercial, vuelo desacoplado forzoso', S.fxIFCS(n2) && S.fxIFCS(n2).desacoplado === true);
    const n3 = nave(); S.ponSalud(n3, 'fcc_a', 0); S.ponSalud(n3, 'fcc_b', 0);
    const d3 = S.fxIFCS(n3);
    comprueba('sin ordenadores de vuelo, ningun eje empuja', d3 && ['ade', 'cab', 'gui', 'ala', 'lat'].every((k) => d3[k] === 0));
    const n4 = nave(); n4.enginesOn = false;
    comprueba('posada y apagada no se le pasa nada al IFCS', S.fxIFCS(n4) === null);
    comprueba('los NPC no tienen sistemas', S.fxDe({ isNPC: true }) === null && S.fxIFCS({ isNPC: true }) === null);
    // 20/10/2026: averias que se notan en las manos (ifcs.js AVERIA_*).
    comprueba('sin los motores de babor, el empuje queda a estribor (la nave guiña a babor)', d.mx > 9 && d.mx < 9.6, `mx ${d.mx} m`);
    const p2 = I.conDanos(p0, d);
    comprueba('...y el perfil del IFCS lo lleva', p2.averia && p2.averia.mx === d.mx && p2.averia.alaB < 1, JSON.stringify(p2.averia));
    const n5 = nave(); S.ponSalud(n5, 'motor_3', 0);
    const d5 = S.fxIFCS(n5);
    comprueba('el motor interior descentra menos que el exterior', d5.mx < 0 && Math.abs(d5.mx) < Math.abs(d.mx) / 2, `motor 3: ${d5.mx} m`);
    const n6 = nave();
    for (const id of ['rcs_gondola_e_proa_alto', 'rcs_gondola_e_popa_alto', 'radiador_e', 'deposito_e']) S.ponSalud(n6, id, 0);
    const d6 = S.fxIFCS(n6);
    // (Sin su radiador, los motores de estribor se quedan sin refrigerante y
    // rinden al 60 %: el empuje tambien se va a babor.)
    comprueba('la gondola de estribor rota sustenta menos de su lado', d6 && d6.alaE < 0.85 && d6.alaB === 1 && d6.mx < 0,
        `babor ${d6.alaB}, estribor ${d6.alaE}; sin refrigerante el empuje se va a ${d6.mx} m`);
    const n7 = nave();
    for (const id of ['motor_1', 'motor_2', 'motor_3', 'motor_4', 'radiador_b', 'radiador_e']) S.ponSalud(n7, id, 0.6);
    comprueba('las piezas al 60 % (al reaparecer) no tuercen la nave', S.fxIFCS(n7) === null);
}

console.log('--- Fase 2: el impacto rompe algo concreto');
{
    const nave = () => ({ modulos: {}, enginesOn: true, x: 0, y: 0, z: 0, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    // Morro +Z y arriba +Y en el mundo: la derecha (estribor) es -X.
    const pe = S.puntoDeEntrada(nave(), { x: -100, y: 0, z: 0 });
    comprueba('un golpe desde estribor entra por estribor', pe && pe[0] > 10, JSON.stringify(pe));
    const pp = S.puntoDeEntrada(nave(), { x: 0, y: 0, z: -100 });
    comprueba('uno desde popa, por popa', pp && pp[1] < -15, JSON.stringify(pp));
    const pa = S.puntoDeEntrada(nave(), { x: 0, y: 100, z: 0 });
    comprueba('uno desde arriba, por el lomo', pa && pa[2] > 8, JSON.stringify(pa));
    let semilla = 7;
    const rnd = () => { semilla = (semilla * 1103515245 + 12345) % 2147483648; return semilla / 2147483648; };
    const n = nave();
    const r = S.impacto(n, 40, { x: -100, y: 0, z: -30 }, rnd);
    comprueba('un golpe fuerte por estribor-popa rompe algo de estribor', r && r.tipo !== 'estructura'
        && (r.tipo === 'linea' || S.PLANO.PIEZAS.find((x) => x.id === r.id).pos[0] > 0), JSON.stringify(r));
    let piezas = 0, lineas = 0;
    for (let i = 0; i < 40; i++) {
        const q = S.impacto(n, 30, { x: -100, y: 0, z: -30 }, rnd);
        if (q && q.tipo === 'pieza') piezas++;
        if (q && q.tipo === 'linea') lineas++;
    }
    comprueba('a fuerza de golpes caen piezas y lineas', piezas > 0 && lineas > 0, `${piezas} piezas, ${lineas} lineas`);
    const rotas = Object.entries(n.sistemas.salud).filter(([, v]) => v < 1).map(([id]) => id);
    comprueba('lo roto esta todo en estribor', rotas.every((id) => S.PLANO.PIEZAS.find((x) => x.id === id).pos[0] > -0.5), rotas.join(','));
    comprueba('cada pieza tocada guarda el fallo de su ficha', rotas.every((id) => {
        const f = n.sistemas.fallos && n.sistemas.fallos[id];
        return f && S.CATALOGO[S.PLANO.PIEZAS.find((x) => x.id === id).tipo].fallos.some((x) => x.id === f);
    }));
    const l = S.limpia(n.sistemas);
    comprueba('el fallo se guarda en la ficha', l.fallos && Object.keys(l.fallos).length === rotas.length);
    S.ponSalud(n, rotas[0], 1);
    comprueba('al reparar una pieza se olvida su fallo', !(n.sistemas.fallos || {})[rotas[0]]);
    comprueba('los NPC no se rompen por dentro', S.impacto({ isNPC: true }, 50, { x: 1, y: 0, z: 0 }) === null);
}

console.log('--- Fase 2: nunca quedarse tirado');
{
    const n = { modulos: {}, enginesOn: false };
    S.ponSalud(n, 'bateria', 0);
    S.de(n);                                    // posada y apagada: el reactor deja de estar en marcha
    n.enginesOn = true;
    let r = S.de(n);
    comprueba('sin bateria, al pedir motores el reactor no arranca', !r.piezas.reactor.op && typeof r.emergencia === 'number',
        String(r.emergencia));
    n._emergenciaDesde = Date.now() - S.ARRANQUE_EMERGENCIA_MS - 10;
    r = S.de(n);
    comprueba('a los 30 s salta el arranque de emergencia', r.piezas.reactor.op && r.emergencia === 'arrancado');
    r = S.de(n);
    comprueba('y el reactor sigue en marcha despues', r.piezas.reactor.op && r.balance.potencia.genera > 0);
}

console.log('--- Fase 3: reparar a pie');
{
    const nave = () => ({ modulos: {}, enginesOn: false, isOnFoot: true, isLanded: true, x: 0, y: 0, z: 0, footX: 3, footY: 0, footZ: 2 });
    const comp = (plano, calidad) => ({ id: 'K' + plano + calidad, tipo: 'comp', plano, nombre: plano, calidad });
    const n = nave();
    S.ponSalud(n, 'bateria', 0.2);
    const t = S.trabajoDe(n, { pieza: 'bateria' });
    comprueba('una pieza rota dice herramienta, minutos y componentes de su ficha',
        t && t.herramienta === S.CATALOGO.bateria.reparacion.herramienta && t.minutos > 0 && Object.keys(t.componentes).length > 0, JSON.stringify(t));
    comprueba('lo sano no se repara', S.trabajoDe(n, { pieza: 'reactor' }) === null);
    let r = S.empiezaReparacion(n, { pieza: 'bateria' }, 0);
    comprueba('sin componentes en el taller no se empieza', !r.ok && r.motivo === 'faltan_componentes' && Object.keys(r.faltan).length > 0, JSON.stringify(r));
    Taller.asegura(n);
    for (const [c, k] of Object.entries(t.componentes)) for (let i = 0; i < k; i++) { n.taller.inv.push(comp(c, 0.9)); n.taller.inv.push(comp(c, 0.4)); }
    const antes = n.taller.inv.length;
    comprueba('en vuelo no se repara', !S.empiezaReparacion(Object.assign(nave(), { isLanded: false, sistemas: n.sistemas, taller: n.taller }), { pieza: 'bateria' }, 0).ok);
    comprueba('desde los mandos tampoco', S.empiezaReparacion(Object.assign(nave(), { isOnFoot: false, sistemas: n.sistemas, taller: n.taller }), { pieza: 'bateria' }, 0).motivo === 'no_a_pie');
    r = S.empiezaReparacion(n, { pieza: 'bateria' }, 0);
    comprueba('con todo, empieza y dice cuanto tarda', r.ok && r.segundos >= 3, JSON.stringify(r));
    comprueba('no se gasta nada al empezar', n.taller.inv.length === antes);
    comprueba('una sola reparacion a la vez', S.empiezaReparacion(n, { pieza: 'bateria' }, 0).motivo === 'ya_reparando');
    comprueba('a mitad no termina', S.avanzaReparacion(n, r.segundos * 500) === null);
    const fin = S.avanzaReparacion(n, r.segundos * 1000 + 1);
    comprueba('al terminar la pieza queda sana', fin && fin.hecha && !(n.sistemas.salud || {}).bateria, JSON.stringify(fin));
    const gastado = antes - n.taller.inv.length;
    comprueba('y se gastan sus componentes, los peores primero', gastado === Object.values(t.componentes).reduce((x, y) => x + y, 0)
        && n.taller.inv.every((x) => x.calidad === 0.9));

    const n2 = nave(); Taller.asegura(n2);
    S.ponLinea(n2, S.COMPILADO.lineas.find((x) => x.red === 'refrigerante').id, 'fuga');
    const idL = Object.keys(n2.sistemas.lineas)[0];
    const tl = S.trabajoDe(n2, { linea: idL });
    comprueba('una fuga se cierra con el kit de juntas', tl && tl.herramienta === 'kit_juntas' && tl.estado === 'fuga', JSON.stringify(tl));
    for (const [c, k] of Object.entries(tl.componentes)) for (let i = 0; i < k; i++) n2.taller.inv.push(comp(c, 0.5));
    r = S.empiezaReparacion(n2, { linea: idL }, 0);
    n2.isOnFoot = false;
    const corta = S.avanzaReparacion(n2, 1);
    comprueba('si se va a los mandos, se interrumpe sin gastar nada', corta && corta.motivo === 'no_a_pie' && !n2._reparando
        && n2.taller.inv.length === Object.values(tl.componentes).reduce((x, y) => x + y, 0));
    n2.isOnFoot = true;
    r = S.empiezaReparacion(n2, { linea: idL }, 0);
    S.avanzaReparacion(n2, r.segundos * 1000 + 1);
    comprueba('y luego se termina: la linea, sana', !n2.sistemas.lineas[idL]);

    const n3 = nave();
    comprueba('una nave sana no cuesta nada en el taller', S.costeTaller(n3) === 0);
    S.ponSalud(n3, 'reactor', 0); S.ponLinea(n3, idL, 'cortada');
    const coste = S.costeTaller(n3);
    const aPie = S.valorComponentes(S.trabajoDe(n3, { pieza: 'reactor' }).componentes) + S.valorComponentes(S.trabajoDe(n3, { linea: idL }).componentes);
    comprueba('el taller cobra 4 veces lo que cuesta a pie', aPie > 0 && coste === Math.ceil(4 * aPie), coste + ' frente a ' + aPie);
    const E = require('../economy.js');
    n3.credits = 100000; n3.armor = n3.maxArmor = 100; n3.hull = n3.maxHull = 100;
    comprueba('y lo mismo en cualquier ciudad', E.repairQuote('refineria', n3).coste === coste && E.repairQuote('gasera', n3).coste === coste);
    const rep = E.applyRepair(n3, 'astillero');
    comprueba('el taller deja la pieza al 80 % y la linea sana', rep.ok && rep.sistemas && n3.sistemas.salud.reactor === 0.8
        && !Object.keys(n3.sistemas.lineas).length, JSON.stringify(rep) + ' ' + JSON.stringify(n3.sistemas));
    comprueba('al 80 % funciona entera', S.de(n3).piezas.reactor.rend === 1);
    comprueba('y el taller ya no la toca ni cobra', S.costeTaller(n3) === 0 && !E.applyRepair(n3, 'astillero').ok);
    comprueba('a mano si se deja al 100 %', !!S.trabajoDe(n3, { pieza: 'reactor' }));

    // Al reaparecer tras un derribo: todo al 60 %, funcionando, y caro de arreglar.
    const n5 = Object.assign(nave(), { enginesOn: true });
    S.ponSalud(n5, 'reactor', 0); S.ponLinea(n5, idL, 'cortada');
    S.asegura(n5).cuadro = { abiertos: [], prioridades: { canon_b: 2 } };
    S.desgastaAlReaparecer(n5);
    const sal = Object.values(n5.sistemas.salud);
    comprueba('al reaparecer, todas las piezas que lleva al 60 %', sal.length > 30 && sal.every((x) => x === 0.6)
        && !n5.sistemas.salud.colector, sal.length + ' piezas');
    comprueba('las lineas, sanas, y el cuadro como lo dejo', !Object.keys(n5.sistemas.lineas).length && n5.sistemas.cuadro.prioridades.canon_b === 2);
    const r5 = S.de(n5);
    comprueba('y vuela entera', Object.values(r5.fx.ejes).every((x) => x >= 1) && r5.fx.escudo === 1 && r5.fx.salto === 1, JSON.stringify(r5.fx.ejes));
    comprueba('morir sale mas caro que el reactor roto en el taller', S.costeTaller(n5) > 4 * S.valorComponentes(S.trabajoDe(n5, { pieza: 'reactor' }).componentes) * 5,
        String(S.costeTaller(n5)));
}

console.log('--- Fase 3: reparar la nave de un compañero');
{
    const nave = (id) => ({ id, modulos: {}, enginesOn: false, isOnFoot: true, isLanded: true, x: 0, y: 0, z: 0, footX: 5000, footY: 0, footZ: 0 });
    const host = nave('anfitriona'); const ayuda = nave('ayudante');
    S.ponSalud(host, 'imu', 0.1);
    Taller.asegura(ayuda); Taller.asegura(host);
    const t = S.trabajoDe(host, { pieza: 'imu' });
    for (const [c, k] of Object.entries(t.componentes)) for (let i = 0; i < k; i++) ayuda.taller.inv.push({ id: 'A' + c + i, tipo: 'comp', plano: c, calidad: 0.5 });
    const r = S.empiezaReparacion(ayuda, { pieza: 'imu' }, 0, host);
    comprueba('de visita, la distancia de su propia nave no cuenta', r.ok, JSON.stringify(r));
    comprueba('la nave que repara queda anotada', ayuda._reparando.nave === 'anfitriona');
    const fin = S.avanzaReparacion(ayuda, r.segundos * 1000 + 1, host);
    comprueba('al terminar se arregla la nave del compañero', fin && fin.hecha && !(host.sistemas.salud || {}).imu);
    comprueba('con los componentes de quien repara', ayuda.taller.inv.length === 0 && host.taller.inv.length === 0);
    S.ponSalud(host, 'imu', 0.1);
    for (const [c, k] of Object.entries(t.componentes)) for (let i = 0; i < k; i++) ayuda.taller.inv.push({ id: 'B' + c + i, tipo: 'comp', plano: c, calidad: 0.5 });
    S.empiezaReparacion(ayuda, { pieza: 'imu' }, 0, host);
    const corta = S.avanzaReparacion(ayuda, 1, null);
    comprueba('si sale de la nave del compañero, se deja', corta && corta.motivo === 'se_fue' && !ayuda._reparando);
    host.isLanded = false;
    comprueba('con la nave del compañero en vuelo, no', S.empiezaReparacion(ayuda, { pieza: 'imu' }, 0, host).motivo === 'en_vuelo');
}

console.log('--- Fase 4: el cuadro');
{
    const nave = () => ({ modulos: {}, enginesOn: true });
    comprueba('veinte disyuntores: los ramales de 800 V y de 28 V del cuadro', S.RAMALES.size === 20, String(S.RAMALES.size));
    const n = nave();
    const esc = 'cuadro.barras~escudo_gen.pot';
    let r = S.ponDisyuntor(n, esc, true);
    comprueba('abrir el del escudo', r.ok);
    let e = S.de(n);
    comprueba('...apaga el generador de escudo', !e.piezas.escudo_gen.op && S.fxDe(n).escudo === 0);
    comprueba('...y no es una averia (no sale en lineas)', !e.lineas[esc]);
    comprueba('el cliente sabe que esta abierto', (S.paraCliente(n).cuadro || {}).abiertos.includes(esc));
    S.ponDisyuntor(n, esc, false);
    comprueba('cerrarlo lo devuelve', S.de(n).piezas.escudo_gen.op && S.fxDe(n).escudo > 0.9);
    comprueba('una linea que no sale del cuadro no tiene disyuntor', S.ponDisyuntor(n, S.COMPILADO.lineas.find((l) => l.pa.pieza !== 'cuadro').id, true).motivo === 'no_es_ramal');
    comprueba('lo vital no cambia de prioridad', S.ponPrioridad(n, 'soporte_vital', 3).motivo === 'vital');
    comprueba('ni fuera del rango', S.ponPrioridad(n, 'canon_b', 9).motivo === 'fuera_de_rango');
    // Sin un convertidor... mejor: con poca potencia, que se corte lo menos importante.
    const n2 = nave();
    S.ponSalud(n2, 'reactor', 0.25);
    const base = S.de(n2);
    const cortadas = Object.entries(base.piezas).filter(([, x]) => x.recortada).map(([id]) => id);
    comprueba('con el reactor tocado algo se recorta', cortadas.length > 0, cortadas.join(','));
    const victima = cortadas[0];
    const prio = S.CATALOGO[S.COMPILADO.piezas.get(victima).tipo].prioridad;
    r = S.ponPrioridad(n2, victima, 1);
    const tras = S.de(n2);
    comprueba('subirle la prioridad lo salva del recorte', r.ok && !tras.piezas[victima].recortada,
        `${victima} (prioridad ${prio} -> 1); ahora recortadas: ${Object.entries(tras.piezas).filter(([, x]) => x.recortada).map(([id]) => id).join(',')}`);
    S.ponPrioridad(n2, victima, prio);
    comprueba('devolverla a la de su ficha la borra', !(n2.sistemas.cuadro.prioridades || {})[victima]);
    const n3 = nave();
    S.ponSalud(n3, 'cuadro', 0);
    comprueba('con el cuadro destrozado los disyuntores no responden', S.ponDisyuntor(n3, esc, true).motivo === 'cuadro_averiado');
    const n4 = nave();
    S.ponDisyuntor(n4, esc, true); S.ponPrioridad(n4, 'canon_b', 2);
    const l = S.limpia(Object.assign({}, n4.sistemas, { cuadro: { abiertos: [esc, 'inventada'], prioridades: { canon_b: 2, reactor: 4, torreta: 99 } } }));
    comprueba('se guarda limpio', JSON.stringify(l.cuadro) === JSON.stringify({ abiertos: [esc], prioridades: { canon_b: 2 } }), JSON.stringify(l.cuadro));
    S.ponSalud(n4, 'motor_1', 0.2);
    S.reparaTodo(n4);
    comprueba('reparar no toca lo que el piloto puso en el cuadro', n4.sistemas.cuadro.abiertos.includes(esc) && !n4.sistemas.salud.motor_1);
    comprueba('el plano lleva los disyuntores', S.planoParaCliente().cuadro.ramales.length === 20);
}

console.log('--- Fase 5: obras de astillero que cambian el grafo');
{
    const nave = (mods = {}) => ({ modulos: mods, enginesOn: true });
    const motoresB = (n) => ['motor_1', 'motor_2'].every((m) => S.de(n).piezas[m].op);
    // Anillo de datos: sin el, cortar la troncal de proa a la gondola de babor la deja sin control.
    const troncal = 'nodo_proa.datos~nodo_gb.datos';
    let n = nave(); S.ponLinea(n, troncal, 'cortada');
    comprueba('de fabrica (estrella), sin la troncal la gondola de babor no responde', !motoresB(n));
    n = nave({ anillo_datos: 1 }); S.ponLinea(n, troncal, 'cortada');
    comprueba('con el anillo de datos, llega por popa', motoresB(n));
    // Segunda alimentacion: cortar la de proa deja la gondola a oscuras salvo con la obra.
    const pot = 'cuadro.barras~rele_gb.ent';
    n = nave(); S.ponLinea(n, pot, 'cortada');
    comprueba('de fabrica, sin su alimentacion la gondola de babor se apaga', !motoresB(n));
    n = nave({ alimentacion_doble: 1 }); S.ponLinea(n, pot, 'cortada');
    comprueba('con la segunda alimentacion, sigue con corriente', motoresB(n));
    // Radiador dorsal: sin los dos de gondola el circuito no enfria y todo va en emergencia.
    n = nave(); S.ponSalud(n, 'radiador_b', 0); S.ponSalud(n, 'radiador_e', 0);
    const sin = S.de(n).piezas.reactor.rend;
    n = nave({ radiador_dorsal: 1 }); S.ponSalud(n, 'radiador_b', 0); S.ponSalud(n, 'radiador_e', 0);
    const con = S.de(n).piezas.reactor.rend;
    comprueba('sin radiadores de gondola el reactor va en emergencia', sin < 1, String(sin));
    comprueba('con el radiador dorsal el circuito sigue enfriando', con === 1, String(con));
    comprueba('el radiador dorsal solo esta con la obra', !S.de(nave()).piezas.radiador_dorsal && !!S.de(nave({ radiador_dorsal: 1 })).piezas.radiador_dorsal);
    comprueba('y con la nave sana nada cambia', JSON.stringify(S.fxDe(nave({ anillo_datos: 1, radiador_dorsal: 1, alimentacion_doble: 1 })))
        === JSON.stringify(S.fxDe(nave())));
    const E = require('../economy.js');
    const nt = nave(); Taller.asegura(nt);
    nt.taller.inv.push({ id: 'P1', tipo: 'pieza', plano: 'pieza_escudo', modulo: 'escudo', nombre: 'Generador de escudo fabricado',
        calidad: 0.71, fabricante: 'Rei', aguante: 3600, aguanteMax: 7200, montada: true });
    const mt = S.paraCliente(nt).montadas || {};
    comprueba('la pieza del taller montada se ve en su sitio del grafo', mt.escudo_gen && mt.escudo_gen.fabricante === 'Rei' && mt.escudo_gen.aguante === 0.5,
        JSON.stringify(mt));
    comprueba('las tres se venden en el astillero', ['anillo_datos', 'radiador_dorsal', 'alimentacion_doble'].every((m) => E.CITY_ROLES.astillero.modulos.includes(m)));
}

console.log('--- Coste');
{
    const t0 = process.hrtime.bigint();
    const N = 300;
    for (let i = 0; i < N; i++) resuelve(i % 2 ? corta('nodo_proa.datos~nodo_gb.datos') : rompe('bomba_frio_b', 'bomba_frio_e'), { uso: peor });
    const ms = Number(process.hrtime.bigint() - t0) / 1e6 / N;
    comprueba('una resolucion completa cuesta menos de 5 ms', ms < 5, `${ms.toFixed(2)} ms`);
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
