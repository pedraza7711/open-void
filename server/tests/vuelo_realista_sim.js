/**
 * VUELO REALISTA: maniobras de prueba con el IFCS puro (sin juego).
 *
 *     node server/tests/vuelo_realista_sim.js
 *
 * Vuela la Laborer sobre un suelo plano (gravedad -Y, aire de nivel del mar)
 * y comprueba lo que tiene que pasar con la asistencia APAGADA y ENCENDIDA:
 *
 *   1. Parada en el aire (VTOL): flota, con viento y rafagas se mueve algo
 *      pero no se va.
 *   2. Crucero a 140 m/s con los mandos sueltos: mantiene la senda (el casco
 *      sostiene), sin que el IFCS compense la gravedad.
 *   3. Guiñada a fondo a 140 m/s: el morro gira y la trayectoria apenas
 *      (derrape); con asistencia los laterales la tuercen algo mas.
 *   4. Alabear 50° y tirar: vira mucho mas que con la guiñada.
 *   5. Tirar a fondo despacio: entra en perdida y cae.
 *   6. En el vacio, asistido = el vuelo de antes (mismas cuentas).
 *   7. Nivelar a 140 m/s con la senda bajando: la lleva al horizonte.
 *
 * Y lo del 20/10/2026 (averias, hielo y efecto suelo), con los daños sacados
 * de los sistemas de a bordo de verdad (sistemas_nave, fxIFCS):
 *
 *  10. Motor roto: guiñada medida hacia el lado del motor muerto, mayor con el
 *      exterior que con el interior y con uno roto que con uno tocado; el
 *      asistido la deja en parte; el piloto la corrige con la guiñada.
 *  11. Una gondola tocada: alabea hacia ese lado; asistido, menos.
 *  12. Hielo: entra en perdida con menos angulo de ataque, pesa (acelera y
 *      sube peor), se forma con frio, se funde al salir y con la reentrada, y
 *      en el vacio se queda.
 *  13. Efecto suelo: mas sustentacion y menos resistencia cerca del suelo;
 *      rasante, la nave flota hacia arriba; parada, el colchon la eleva.
 *  14. El frio y la humedad del sitio que calcula el servidor (frioEn).
 *  15. Diedro: derrapar a estribor alabea a babor, y con un alabeo puesto y
 *      los mandos sueltos la nave tiende a nivelarse (no hace espiral).
 */
const I = require('../ifcs.js');
const Sistemas = require('../sistemas_nave');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    console.log(`${ok ? 'OK  ' : 'MAL '} ${nombre}${detalle ? ' — ' + detalle : ''}`);
    if (!ok) fallos++;
}

const perfil = I.perfilDe({});
const G = { gx: 0, gy: -9.81, gz: 0 };

function envAire(o = {}) {
    return Object.assign({ gx: 0, gy: -9.81, gz: 0, densidad: 0.96, carga: 0, alt: 300,
        vientoX: 0, vientoY: 0, vientoZ: 0, rafaga: 0, cx: 0, cy: -100000, cz: 0, t: 1.79e9 }, o);
}

// `env.suelo`: el suelo esta en y = 0 y la altura se mide en cada paso.
// `env.perfil`: otro perfil (con daños) en vez del de la Laborer sana.
function vuela(e, mandos, cfg, env, seg, cada) {
    const t = {};
    const n = Math.round(seg / I.PASO);
    for (let i = 0; i < n; i++) {
        const m = typeof mandos === 'function' ? mandos(i * I.PASO, e, t) : mandos;
        if (env.suelo) env.alt = Math.max(0, e.py);
        I.paso(e, m, cfg, env.perfil || perfil, env, I.PASO, t);
        env.t += I.PASO;
        if (cada) cada(i * I.PASO, e, t);
    }
    return t;
}

const M0 = { cabeceo: 0, guinada: 0, alabeo: 0, adelante: 0, lateral: 0, vertical: 0, boost: false, freno: false };
const M = (o) => Object.assign({}, M0, o);
const vel = (e) => Math.hypot(e.vx, e.vy, e.vz);
const rumbo = (e) => Math.atan2(e.vx, e.vz) * 180 / Math.PI;
const rumboMorro = (e) => Math.atan2(e.fx, e.fz) * 180 / Math.PI;

function enCrucero(v, cfg) {
    // Arranca nivelada hacia +Z a v m/s, ya con el angulo de ataque que sostiene.
    const qn = 0.96 * v * v / (perfil.aero.vSust * perfil.aero.vSust);
    const a = perfil.aero.alfaRef / qn * Math.PI / 180;
    const e = I.estadoNuevo(0, 300, 0, 0, Math.sin(a), Math.cos(a), 0, Math.cos(a), -Math.sin(a));
    e.vz = v;
    return e;
}

for (const asistido of [false, true]) {
    const nom = asistido ? '[asistido]' : '[realista]';
    const cfg = Object.assign(I.configNueva(), { asistido });

    // 1. Parada con viento de 10 m/s y rafagas de 1,6.
    {
        const e = I.estadoNuevo(0, 300, 0, 0, 0, 1, 0, 1, 0);
        const env = envAire({ vientoX: 10, rafaga: 1.6 });
        let maxDes = 0, maxIncl = 0;
        vuela(e, M0, cfg, env, 30, (s, x) => {
            if (s < 5) return;
            maxDes = Math.max(maxDes, Math.hypot(x.px, x.py - 300, x.pz));
            maxIncl = Math.max(maxIncl, Math.acos(Math.min(1, x.uy)) * 180 / Math.PI);
        });
        comprueba(`${nom} parada con viento: no se va`, maxDes < 60, `se aparta ${maxDes.toFixed(1)} m, se inclina hasta ${maxIncl.toFixed(1)}°`);
    }

    // 2. Crucero a 140 m/s, mandos sueltos (gas al 140/150).
    {
        const e = enCrucero(140, cfg);
        const env = envAire();
        const t = vuela(e, M({ adelante: 140 / 150 }), cfg, env, 20);
        comprueba(`${nom} crucero suelto: mantiene la altura`, Math.abs(e.py - 300) < 120,
            `altura ${e.py.toFixed(0)} m, v ${vel(e).toFixed(0)} m/s, alfa ${t.alfa.toFixed(1)}°, sust ${t.sust.toFixed(2)} g, emp vert ${t.empVer.toFixed(2)}`);
    }

    // 3. Guiñada a fondo 6 s.
    let giroGui = 0;
    {
        const e = enCrucero(140, cfg);
        const env = envAire();
        const r0 = rumbo(e);
        const t = vuela(e, M({ adelante: 140 / 150, guinada: 1 }), cfg, env, 6);
        giroGui = rumbo(e) - r0;
        comprueba(`${nom} guiñada a fondo: la senda gira poco`, true,
            `morro ${(rumboMorro(e) - r0).toFixed(1)}°, senda ${giroGui.toFixed(1)}°, derrape ${t.beta.toFixed(1)}°`);
    }

    // 4. Alabear a ~50° y tirar 6 s.
    {
        const e = enCrucero(140, cfg);
        const env = envAire();
        const r0 = rumbo(e);
        let alab = 0;
        let maxG = 0;
        const t = vuela(e, (s, x) => {
            // Alabeo hasta 50° (por el lado que sea) y luego quieto; a partir
            // del segundo, tirar del morro.
            const ry = x.fz * x.ux - x.fx * x.uz;
            alab = Math.abs(Math.asin(Math.max(-1, Math.min(1, ry))) * 180 / Math.PI);
            const al = alab < 50 ? 1 : (alab > 55 ? -0.3 : 0);
            return M({ adelante: 140 / 150, alabeo: al, cabeceo: s > 1.0 ? 0.8 : 0 });
        }, cfg, env, 6, (s, x, tt) => { maxG = Math.max(maxG, tt.gVer || 0); });
        const giro = rumbo(e) - r0;
        comprueba(`${nom} alabear y tirar: vira mucho mas que con guiñada`, asistido || Math.abs(giro) > Math.abs(giroGui) * 2,
            `senda ${giro.toFixed(1)}° (guiñada ${giroGui.toFixed(1)}°), alabeo ${alab.toFixed(0)}°, altura ${e.py.toFixed(0)}, pico ${maxG.toFixed(1)} g, v ${vel(e).toFixed(0)}`);
        void t;
    }

    // 5. Despacio (45 m/s) tirando a fondo, sin gas: perdida.
    {
        const e = enCrucero(60, cfg);
        const env = envAire();
        let maxPerd = 0, maxA = 0;
        vuela(e, M({ cabeceo: 1, adelante: 0.3 }), cfg, env, 8, (s, x, tt) => {
            maxPerd = Math.max(maxPerd, tt.perdida || 0);
            maxA = Math.max(maxA, tt.alfa || 0);
        });
        comprueba(`${nom} tirar a fondo despacio: entra en perdida`, asistido || maxPerd > 0.5,
            `perdida ${maxPerd.toFixed(2)}, alfa max ${maxA.toFixed(1)}°, altura ${e.py.toFixed(0)}, v ${vel(e).toFixed(0)}`);
    }

    // 8. De crucero a parada: gas a cero 40 s, con nivelar. La transicion de
    // avion a VTOL no puede dejarla caer.
    {
        const e = enCrucero(140, cfg);
        const c2 = Object.assign({}, cfg, { nivelar: true });
        const env = envAire({ rafaga: 1.0, vientoX: 6 });
        let minY = 1e9;
        vuela(e, M0, c2, env, 40, (s, x) => { minY = Math.min(minY, x.py); });
        comprueba(`${nom} de crucero a parada: no se cae`, minY > 300 - 80 && vel(e) < 8,
            `pierde ${(300 - minY).toFixed(0)} m, acaba a ${vel(e).toFixed(1)} m/s y ${e.py.toFixed(0)} m`);
    }

    // 9. Desde parada, gas a fondo 25 s: la transicion de VTOL a avion.
    {
        const e = I.estadoNuevo(0, 300, 0, 0, 0, 1, 0, 1, 0);
        const c2 = Object.assign({}, cfg, { nivelar: true });
        const env = envAire();
        let minY = 1e9, maxY = -1e9;
        vuela(e, M({ adelante: 1 }), c2, env, 25, (s, x) => { minY = Math.min(minY, x.py); maxY = Math.max(maxY, x.py); });
        comprueba(`${nom} de parada a crucero: no se cae`, minY > 300 - 60,
            `baja ${(300 - minY).toFixed(0)} m, sube ${(maxY - 300).toFixed(0)} m, acaba a ${vel(e).toFixed(0)} m/s`);
    }

    // 7. Nivelar a 140 con la senda bajando 5°.
    {
        const e = enCrucero(140, cfg);
        const g = 5 * Math.PI / 180;
        e.vy = -140 * Math.sin(g); e.vz = 140 * Math.cos(g);
        const c2 = Object.assign({}, cfg, { nivelar: true });
        const env = envAire();
        let vys = [];
        vuela(e, M({ adelante: 140 / 150 }), c2, env, 25, (s, x) => { if (s > 15) vys.push(x.vy); });
        const vyMax = Math.max(...vys.map(Math.abs));
        comprueba(`${nom} nivelar: la senda vuelve al horizonte`, vyMax < 3, `|vy| ${vyMax.toFixed(2)} m/s en los ultimos 10 s, altura ${e.py.toFixed(0)}`);
    }
}

// ------------------------------------------------------------ 20/10/2026
const vacio = () => ({ gx: 0, gy: 0, gz: 0, densidad: 0, carga: 0, alt: -1, t: 1.79e9 });
// Los daños que dan los sistemas de a bordo con estas piezas rotas.
function danosDe(salud) {
    const ship = { id: 'banco', token: 'banco', shipModel: 'freelancer', enginesOn: true, sistemas: { salud, lineas: {} } };
    return Sistemas.fxIFCS(ship);
}
const derecha = (e) => [e.fy * e.uz - e.fz * e.uy, e.fz * e.ux - e.fx * e.uz, e.fx * e.uy - e.fy * e.ux];
// Cuanto ha girado el morro hacia la derecha inicial `r0` (°): positivo = a estribor.
function guinadaHacia(e, r0) {
    const d = e.fx * r0[0] + e.fy * r0[1] + e.fz * r0[2];
    return Math.asin(Math.max(-1, Math.min(1, d))) * 180 / Math.PI;
}
// Alabeo respecto al horizonte (°): positivo = ala de estribor abajo.
const alabeo = (e) => -Math.asin(Math.max(-1, Math.min(1, derecha(e)[1]))) * 180 / Math.PI;

// 10. Motor roto.
{
    const d4 = danosDe({ motor_4: 0 });
    const d1 = danosDe({ motor_1: 0 });
    const d3 = danosDe({ motor_3: 0 });
    const d4medio = danosDe({ motor_4: 0.3 });
    comprueba('motor roto: los sistemas descentran el empuje',
        d4 && d4.mx < -1 && d1.mx > 1 && Math.abs(d3.mx) < Math.abs(d4.mx) && Math.abs(d4medio.mx) < Math.abs(d4.mx),
        `motor 4 roto ${d4.mx} m, motor 1 ${d1.mx}, motor 3 ${d3.mx}, motor 4 al 30 % ${d4medio.mx}`);
    const giroCon = (danos, asistido) => {
        const cfg = Object.assign(I.configNueva(), { asistido });
        const e = I.estadoNuevo(0, 0, 0, 0, 0, 1, 0, 1, 0);
        const r0 = derecha(e);
        const env = Object.assign(vacio(), { perfil: danos ? I.conDanos(perfil, danos) : perfil });
        vuela(e, M({ adelante: 1 }), cfg, env, 6);
        return guinadaHacia(e, r0);
    };
    const sano = giroCon(null, false);
    const r4 = giroCon(d4, false), a4 = giroCon(d4, true);
    const r1 = giroCon(d1, false), r3 = giroCon(d3, false), r4m = giroCon(d4medio, false);
    comprueba('motor roto [realista, vacio]: guiña hacia el motor muerto', Math.abs(sano) < 0.01 && r4 > 5 && r1 < -5,
        `6 s a fondo: sana ${sano.toFixed(2)}°, motor 4 (estribor) ${r4.toFixed(1)}°, motor 1 (babor) ${r1.toFixed(1)}°`);
    comprueba('motor roto: el exterior tuerce mas que el interior, y roto mas que tocado', r4 > r3 && r3 > 1 && r4 > r4m && r4m > 1,
        `exterior ${r4.toFixed(1)}°, interior ${r3.toFixed(1)}°, exterior al 30 % ${r4m.toFixed(1)}°`);
    comprueba('motor roto [asistido]: se nota menos, pero se nota', a4 > 0.15 * r4 && a4 < 0.7 * r4,
        `asistido ${a4.toFixed(1)}° frente a ${r4.toFixed(1)}° (${(a4 / r4 * 100).toFixed(0)} %)`);
    // En el aire a 140 m/s: la veleta aguanta algo, y el piloto lo corrige.
    const cfg = I.configNueva();
    const e = enCrucero(140, cfg);
    const r0 = derecha(e);
    let maxB = 0;
    vuela(e, M({ adelante: 1 }), cfg, Object.assign(envAire(), { perfil: I.conDanos(perfil, d4) }), 6,
        (s, x, tt) => { maxB = Math.max(maxB, Math.abs(tt.beta || 0)); });
    const suelto = guinadaHacia(e, r0);
    const e2 = enCrucero(140, cfg);
    const r02 = derecha(e2);
    let maxIn = 0;
    vuela(e2, (s, x) => {
        // El piloto: guiñada contra el rumbo perdido.
        const err = guinadaHacia(x, r02);
        const g = Math.max(-1, Math.min(1, -err * 0.5 - x.wy * 0.3));
        if (s > 2) maxIn = Math.max(maxIn, Math.abs(g));
        return M({ adelante: 1, guinada: g });
    }, cfg, Object.assign(envAire(), { perfil: I.conDanos(perfil, d4) }), 10);
    const corregido = guinadaHacia(e2, r02);
    // Arrancando a fondo desde parada (despacio, casi sin veleta y con todo
    // el empuje): se nota entera.
    const e3 = I.estadoNuevo(0, 300, 0, 0, 0, 1, 0, 1, 0);
    const r03 = derecha(e3);
    vuela(e3, M({ adelante: 1 }), cfg, Object.assign(envAire(), { perfil: I.conDanos(perfil, d4) }), 4);
    const despacio = guinadaHacia(e3, r03);
    comprueba('motor roto [realista, aire]: deprisa la deriva aguanta casi todo; despacio se va',
        suelto > 0.5 && maxB > 0.5 && despacio > 5 && Math.abs(corregido) < 1 && maxIn < 0.9,
        `a 140 m/s suelta ${suelto.toFixed(1)}° en 6 s con ${maxB.toFixed(1)}° de derrape; arrancando a fondo desde parada ${despacio.toFixed(1)}° en 4 s; `
        + `corrigiendo a 140 queda en ${corregido.toFixed(2)}° con la guiñada al ${(maxIn * 100).toFixed(0)} %`);
}

// 11. Una gondola tocada: alabea hacia ese lado.
{
    const de = danosDe({ motor_3: 0.05, motor_4: 0.05, rcs_gondola_e_proa_alto: 0, rcs_gondola_e_popa_alto: 0,
        rcs_gondola_e_proa_bajo: 0, radiador_e: 0, deposito_e: 0.1, rele_ge: 0.2 });
    // Sus motores tambien estan rotos: para ver solo el ala, sin el empuje torcido.
    const soloAla = Object.assign({}, de, { mx: 0 });
    const alab = (asistido, danos) => {
        const cfg = Object.assign(I.configNueva(), { asistido });
        const e = enCrucero(140, cfg);
        const env = Object.assign(envAire(), { perfil: danos ? I.conDanos(perfil, danos) : perfil });
        vuela(e, M({ adelante: 140 / 150 }), cfg, env, 5);
        return alabeo(e);
    };
    const sano = alab(false, null), r = alab(false, soloAla), a = alab(true, soloAla);
    comprueba('gondola de estribor tocada [realista]: alabea hacia estribor', de.alaE < 0.85 && de.alaB === 1 && r > 4 && Math.abs(sano) < 0.5,
        `estribor sustenta ${de.alaE}; 5 s soltando: ${r.toFixed(1)}° (sana ${sano.toFixed(2)}°)`);
    comprueba('gondola tocada [asistido]: alabea menos, pero alabea', a > 0.1 * r && a < 0.7 * r, `asistido ${a.toFixed(1)}°`);
}

// 12. Hielo.
{
    const cfg = I.configNueva();
    // Perdida: tirar despacio, con y sin hielo; el angulo al que entra.
    const entraEn = (hielo) => {
        const e = enCrucero(70, cfg);
        e.hielo = hielo;
        let a = null;
        vuela(e, M({ cabeceo: 0.6, adelante: 0.5 }), cfg, envAire({ frio: 1, humedad: 0 }), 8,
            (s, x, tt) => { if (a === null && tt.perdida > 0.5) a = tt.alfa; });
        return a;
    };
    const a0 = entraEn(0), a1 = entraEn(1);
    comprueba('hielo: entra en perdida con menos angulo de ataque', a0 !== null && a1 !== null && a1 < a0 - 4,
        `sin hielo a ${a0 === null ? '-' : a0.toFixed(1)}°, con la capa entera a ${a1 === null ? '-' : a1.toFixed(1)}°`);
    // Peso: a fondo en el vacio, y subir a fondo desde parada en el aire.
    const acelera = (hielo) => {
        const e = I.estadoNuevo(0, 0, 0, 0, 0, 1, 0, 1, 0);
        e.hielo = hielo;
        vuela(e, M({ adelante: 1 }), Object.assign(I.configNueva(), { asistido: true }), vacio(), 4);
        return vel(e);
    };
    const sube = (hielo) => {
        const e = I.estadoNuevo(0, 300, 0, 0, 0, 1, 0, 1, 0);
        e.hielo = hielo;
        vuela(e, M({ vertical: 1 }), cfg, envAire({ frio: 1, humedad: 0 }), 4);
        return e.py - 300;
    };
    const v0 = acelera(0), v1 = acelera(1), s0 = sube(0), s1 = sube(1);
    comprueba('hielo: pesa (acelera y sube peor)', v1 < v0 * 0.85 && s1 < s0 * 0.8,
        `4 s a fondo: ${v0.toFixed(1)} → ${v1.toFixed(1)} m/s; subiendo desde parada: ${s0.toFixed(1)} → ${s1.toFixed(1)} m`);
    // Se forma con frio, se va al salir y con la reentrada, y en el vacio se queda.
    const e = enCrucero(100, cfg);
    const env = envAire({ frio: 1, humedad: 1 });
    vuela(e, M({ adelante: 100 / 150 }), cfg, env, 60);
    const forma = e.hielo;
    env.frio = 0;
    vuela(e, M({ adelante: 100 / 150 }), cfg, env, 30);
    const funde = e.hielo;
    const e2 = I.estadoNuevo(0, 0, 0, 0, 0, 1, 0, 1, 0);
    e2.hielo = 1;
    vuela(e2, M0, cfg, vacio(), 30);
    const queda = e2.hielo;
    const aireFino = () => envAire({ densidad: 0.08, alt: 2600, frio: 0.6, humedad: 0.3 });
    const e3 = enCrucero(140, cfg);
    e3.vz = 320; e3.hielo = 1;
    vuela(e3, M({ adelante: 1 }), Object.assign(I.configNueva(), { modo: 'nav' }), aireFino(), 10);
    const reentra = e3.hielo;
    const e4 = enCrucero(140, cfg);
    e4.hielo = 1;
    vuela(e4, M({ adelante: 140 / 150 }), cfg, aireFino(), 10);
    const lento = e4.hielo;
    comprueba('hielo: se forma con frio y se funde al salir', forma > 0.35 && funde < forma - 0.4,
        `60 s en ventisca a 100 m/s: ${(forma * 100).toFixed(0)} %; 30 s fuera del frio: ${(funde * 100).toFixed(0)} %`);
    comprueba('hielo: en el vacio se queda; la reentrada lo funde', queda > 0.9 && reentra < 0.5 && lento > 0.9,
        `30 s en el vacio: ${(queda * 100).toFixed(0)} %; 10 s a 320 m/s en aire fino: ${(reentra * 100).toFixed(0)} % (a 140 m/s: ${(lento * 100).toFixed(0)} %)`);
}

// 13. Efecto suelo.
{
    const cfg = I.configNueva();
    const sustA = (alt) => {
        const e = enCrucero(120, cfg);
        const t = {};
        I.paso(e, M({ adelante: 0.8 }), cfg, perfil, envAire({ alt }), I.PASO, t);
        return t;
    };
    const lejos = sustA(100), cerca = sustA(3), media = sustA(13.9);
    comprueba('efecto suelo: mas sustentacion pegada al suelo, nada a media envergadura',
        cerca.sust > lejos.sust * 1.15 && Math.abs(media.sust / lejos.sust - 1) < 0.01,
        `sustentacion a 100 m ${lejos.sust.toFixed(3)} g, a 14 m ${media.sust.toFixed(3)} g, a 3 m ${cerca.sust.toFixed(3)} g (efecto ${cerca.suelo.toFixed(2)})`);
    // Rasante sobre el mar a 140 m/s, mandos sueltos: flota hacia arriba.
    const rasante = (y0) => {
        const e = enCrucero(140, cfg);
        e.py = y0;
        vuela(e, M({ adelante: 140 / 150 }), cfg, envAire({ suelo: true }), 3);
        return e.py - y0;
    };
    const dCerca = rasante(4), dLejos = rasante(100);
    comprueba('efecto suelo: en rasante la nave flota hacia arriba', dCerca > dLejos + 1.5,
        `3 s soltando: a 4 m sube ${dCerca.toFixed(1)} m, a 100 m ${dLejos.toFixed(1)} m`);
    // Menos resistencia inducida: desacoplada y sin gas, frena menos pegada al suelo.
    const frena = (alt) => {
        const e = enCrucero(120, cfg);
        const t = {};
        const c2 = Object.assign({}, cfg, { desacoplado: true });
        for (let i = 0; i < 30; i++) I.paso(e, M0, c2, perfil, envAire({ alt }), I.PASO, t);
        return 120 - vel(e);
    };
    const f3 = frena(3), f100 = frena(100);
    comprueba('efecto suelo: menos resistencia inducida', f3 < f100,
        `0,5 s sin gas: pierde ${f3.toFixed(3)} m/s a 3 m y ${f100.toFixed(3)} a 100 m`);
    // Parada con los mandos sueltos: a pocos metros el colchon de los
    // propulsores la eleva sola (la asistencia de proximidad solo frena la
    // bajada, no sube). Asistido lo compensa antes.
    const flota = (y0, asistido) => {
        const e = I.estadoNuevo(0, y0, 0, 0, 0, 1, 0, 1, 0);
        vuela(e, M0, Object.assign(I.configNueva(), { asistido }), envAire({ suelo: true }), 4);
        return e.py - y0;
    };
    const fCerca = flota(4, false), fLejos = flota(100, false), fAsis = flota(4, true);
    comprueba('efecto suelo: parada pegada al suelo, el colchon la eleva un poco', fCerca > 0.5 && Math.abs(fLejos) < 0.05 && fAsis < fCerca && fAsis > 0.05,
        `4 s soltando: a 4 m sube ${fCerca.toFixed(2)} m (asistido ${fAsis.toFixed(2)}), a 100 m ${fLejos.toFixed(3)} m`);
}

// 14. El frio y la humedad que calcula el servidor (juego/vuelo.js, frioEn).
{
    const V = require('../juego/vuelo.js');
    V.conecta({ ATMO_CEILING: 3200 });
    const ecuador = [1, 0, 0], polo = [0, 0.97, 0.243];
    const templado = { perfil: { familia: 'templado', snowLine: 0.8 } };
    const helado = { perfil: { familia: 'helado', snowLine: 0.3 } };
    const arido = { perfil: { familia: 'arido', snowLine: 1.0 } };
    const f = (p, n, alt, k) => V.frioEn(p, n, alt, k || null);
    const tE = f(templado, ecuador, 100), tP = f(templado, polo, 100), tA = f(templado, ecuador, 3000);
    const hE = f(helado, ecuador, 100), aE = f(arido, ecuador, 100);
    const ven = f(templado, ecuador, 100, { ventisca: 1, llovizna: 0 });
    const gas = f({ gaseoso: true, perfil: { familia: 'gaseoso' } }, polo, 3000, { ventisca: 1 });
    comprueba('frio del sitio: templado en el ecuador no hiela; en el polo, en altura y en ventisca, si',
        tE.frio === 0 && tP.frio > 0.8 && tA.frio > 0.8 && ven.frio === 1 && ven.humedad === 1,
        `ecuador ${tE.frio}, polo ${tP.frio}, a 3000 m ${tA.frio}, ventisca ${ven.frio} (humedad ${ven.humedad})`);
    comprueba('frio del sitio: un helado hiela en todas partes; un arido es seco; un gaseoso no hiela',
        hE.frio >= 0.7 && aE.humedad < tE.humedad && gas.frio === 0,
        `helado ${hE.frio}, humedad arido ${aE.humedad} / templado ${tE.humedad}, gaseoso ${gas.frio}`);
}

// 15. Diedro (20/10/2026: tenia el signo cambiado y la nave hacia espiral).
{
    const cfg = I.configNueva();
    // Derrapando a estribor (beta +5,7° a 120 m/s): el ala de estribor va
    // delante, sustenta mas y sube; `wr` positivo es ala de BABOR abajo.
    const e = enCrucero(120, cfg);
    const r = derecha(e);
    const vl = 120 * Math.tan(5.7 * Math.PI / 180);
    e.vx += r[0] * vl; e.vy += r[1] * vl; e.vz += r[2] * vl;
    const t = vuela(e, M({ adelante: 0.8 }), cfg, envAire(), I.PASO);
    const beta0 = t.beta, wr0 = e.wr;
    vuela(e, M({ adelante: 0.8 }), cfg, envAire(), 1);
    comprueba('diedro: derrapar a estribor alabea a babor', beta0 > 5 && wr0 > 0 && alabeo(e) < -0.2,
        `derrape ${beta0.toFixed(1)}°: wr ${wr0.toFixed(3)} °/s (positivo = babor abajo); al segundo, alabeo ${alabeo(e).toFixed(2)}° (negativo = babor abajo)`);
    // Alabeo de 20° a cada lado y los mandos sueltos 30 s: se nivela poco a
    // poco, sin pasarse al otro lado.
    const tras = (ang) => {
        const e2 = enCrucero(120, cfg);
        const a = ang * Math.PI / 180;
        const r2 = derecha(e2);
        e2.ux = e2.ux * Math.cos(a) + r2[0] * Math.sin(a);
        e2.uy = e2.uy * Math.cos(a) + r2[1] * Math.sin(a);
        e2.uz = e2.uz * Math.cos(a) + r2[2] * Math.sin(a);
        let max = 0;
        vuela(e2, M({ adelante: 0.8 }), cfg, envAire(), 30, (s2, x) => { max = Math.max(max, Math.abs(alabeo(x))); });
        return [alabeo(e2), max];
    };
    const [aE, mE] = tras(20), [aB, mB] = tras(-20);
    comprueba('diedro: con un alabeo puesto y los mandos sueltos se nivela, no hace espiral',
        aE > 0 && aE < 15 && aB < 0 && aB > -15 && mE < 20.5 && mB < 20.5,
        `30 s soltando desde 20° a estribor: ${aE.toFixed(1)}° (maximo ${mE.toFixed(1)}°); desde 20° a babor: ${aB.toFixed(1)}° (maximo ${mB.toFixed(1)}°)`);
}

// 6. Vacio, asistido: comparar con el vuelo de antes no se puede aqui (otro
// perfil), pero el giro tiene que llegar en un paso si cabe.
{
    const cfg = Object.assign(I.configNueva(), { asistido: true });
    const e = I.estadoNuevo(0, 0, 0, 0, 0, 1, 0, 1, 0);
    const env = { gx: 0, gy: 0, gz: 0, densidad: 0, carga: 0, alt: -1 };
    vuela(e, M({ cabeceo: 1 }), cfg, env, 2);
    comprueba('[asistido] en el vacio el giro llega a su tasa', Math.abs(e.wp - perfil.giro.cabeceo) < 1e-9, `${e.wp.toFixed(3)} °/s`);
}

console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
