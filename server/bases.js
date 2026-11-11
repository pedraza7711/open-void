'use strict';

// ============================================================
//  BASES DEL DESIERTO: EL GENERADOR
//
//  De una semilla sale el plano entero de una base enemiga de superficie:
//  que pieza va en cada sitio, por donde se entra al interior, donde estan
//  los lanzadores antiaereos y quien la vigila. Es PURO y determinista: la
//  misma semilla da la misma base. Lo corre solo el servidor; el cliente
//  recibe el plano ya hecho y lo monta (BaseDesierto.gd), igual que las
//  estaciones abandonadas.
//
//  EL MARCO. Todo va en coordenadas locales del plano tangente de la base
//  (como los puestos de carga, ver puestos.js): x y z sobre la cubierta,
//  y hacia arriba, cubierta a y = 0. El juego lo pasa al planeta con
//  Puestos.aPlaneta.
//
//  LAS PIEZAS son las de tools/blender_base_kit.py (client/assets/base); de
//  cada una se sabe su huella, sus cajas solidas y sus anclas por
//  base_colisiones.json, que escribe ese mismo script. Solo se giran en
//  cuartos de vuelta: la pieza con `rot` r es la canonica girada r cuartos
//  N->E (en Godot, -r*90 grados sobre Y), y sus cajas siguen alineadas.
//
//  QUE HACE QUE DOS BASES NO SE PAREZCAN. El arquetipo (cuatro, sacados de
//  las laminas: vigia en meseta, nucleo sobre cañon, terraformacion e
//  industrial) decide el heroe del centro, que edificios abundan, si hay
//  pasarelas o tuberias y como es el muro. Encima, la faccion (color de
//  acento y atuendos), el numero de radios, sus angulos, el tamaño y la
//  variante del heroe.
// ============================================================

const KIT = require('./base_colisiones.json');

const ARQUETIPOS = {
    vigia_meseta: {
        nombre: 'Puesto de vigilancia',
        heroes: ['bd_heroe_torre_sensor_v0', 'bd_heroe_torre_sensor_v1'],
        edificios: { bd_hab_modulo: 4, bd_bunker_municion: 4, bd_centro_mando: 1, bd_hangar: 1, bd_planta_energia: 1,
            bd_almacen: 1, bd_tanques: 1, bd_hospital: 1 },
        unicos: ['bd_centro_mando', 'bd_hangar'],
        tuberias: 0.25, pasarelas: 0.1, plataformas: [1, 2], muro: 'completo', vls: [6, 8],
    },
    canon_puentes: {
        nombre: 'Complejo de investigación',
        heroes: ['bd_heroe_espira_nucleo_v0', 'bd_heroe_espira_nucleo_v1'],
        edificios: { bd_hab_modulo: 4, bd_hidroponia: 3, bd_almacen: 1, bd_centro_mando: 1, bd_tanques: 2, bd_hospital: 1,
            bd_planta_energia: 1 },
        unicos: ['bd_centro_mando'],
        tuberias: 0.3, pasarelas: 0.7, plataformas: [2, 3], muro: 'barreras', vls: [5, 7],
    },
    terraformacion: {
        nombre: 'Complejo de terraformación',
        heroes: ['bd_heroe_torres_cupula_v0', 'bd_heroe_torres_cupula_v1'],
        edificios: { bd_cupula_bioma: 4, bd_tanques: 2, bd_planta_energia: 2, bd_hab_modulo: 2, bd_almacen: 1,
            bd_centro_mando: 1, bd_hidroponia: 1 },
        unicos: ['bd_centro_mando'],
        tuberias: 0.8, pasarelas: 0.15, plataformas: [1, 2], muro: 'completo', vls: [6, 8],
    },
    industrial: {
        nombre: 'Planta de procesado',
        heroes: ['bd_heroe_chimeneas_v0', 'bd_heroe_chimeneas_v1'],
        edificios: { bd_almacen: 3, bd_hangar: 1, bd_tanques: 3, bd_planta_energia: 2, bd_bunker_municion: 2,
            bd_centro_mando: 1, bd_hab_modulo: 1 },
        unicos: ['bd_centro_mando', 'bd_hangar'],
        tuberias: 0.9, pasarelas: 0.3, plataformas: [1, 2], muro: 'completo', vls: [7, 9],
    },
};
const LISTA_ARQUETIPOS = Object.keys(ARQUETIPOS);

// Quien la ocupa: color de acento (bd_acento, bd_luz_acento) y que llevan
// puesto (client/personaje/godot/conjuntos), como FACCIONES de estaciones.js.
const FACCIONES = {
    vanguardia: { nombre: 'Vanguardia Expedicionaria', acento: [0.85, 0.40, 0.07],
        atuendos: ['Soldado_Imperial', 'Comando_Pesado', 'Francotirador'], armas: ['rifle_pulsos', 'blaster'] },
    consorcio: { nombre: 'Seguridad del Consorcio', acento: [0.95, 0.62, 0.10],
        atuendos: ['Mercenario_Clan', 'Tecnico', 'Francotirador'], armas: ['rifle_pulsos', 'pistola_ligera'] },
    renegados: { nombre: 'Renegados del Polvo', acento: [0.70, 0.16, 0.10],
        atuendos: ['Merodeador', 'Bandido_Swoop', 'Carronero'], armas: ['blaster', 'pistola_ligera', 'rifle_pulsos'] },
    sindicato: { nombre: 'Sindicato Cobalto', acento: [0.15, 0.45, 0.85],
        atuendos: ['Cyborg_Mercenario', 'Comando_Pesado', 'Francotirador'], armas: ['rifle_pulsos', 'blaster'] },
};
const LISTA_FACCIONES = Object.keys(FACCIONES);

// Holgura entre piezas (m) y margen al muro.
const HOLGURA = 4.0;
const PASO_OCUPA = 2.0;
// Por donde patrullan los guardias: ningun punto de una ruta a menos de esto de una caja solida.
const HUECO_RUTA = 1.2;

function rng(semilla) {
    let s = (Math.floor(Math.abs(semilla)) >>> 0) ^ 0x9e3779b9;
    return () => {
        s = (s + 0x6d2b79f5) >>> 0;
        let t = s;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function elige(azar, lista) {
    return lista[Math.floor(azar() * lista.length) % lista.length];
}

function eligePeso(azar, pesos) {
    let total = 0;
    for (const k in pesos) total += pesos[k];
    let r = azar() * total;
    for (const k in pesos) {
        r -= pesos[k];
        if (r <= 0) return k;
    }
    return Object.keys(pesos)[0];
}

function entre(azar, a, b) {
    return a + azar() * (b - a);
}

/** (x, z) girado `lado` cuartos de vuelta N->E (igual que el kit de Blender). */
function rq(x, z, lado) {
    for (let i = 0; i < ((lado % 4) + 4) % 4; i++) {
        const t = x;
        x = -z;
        z = t;
    }
    return [x, z];
}

/** Huella [ancho x, fondo z] de una pieza girada. */
function huella(nombre, rot) {
    const h = KIT.huellas[nombre] || [2, 2];
    return rot % 2 ? [h[1], h[0]] : [h[0], h[1]];
}

/** Las cajas solidas de una pieza puesta, en el marco de la base: [cx, cy, cz, sx, sy, sz]. */
function cajasDe(p) {
    const out = [];
    if (p.cim) {
        // El zocalo de hormigon: toda la huella, de la pieza hacia abajo.
        const [w, d] = huella(p.n, p.r);
        out.push([p.x, (p.y || 0) - p.cim / 2, p.z, w, p.cim, d]);
    }
    for (const c of KIT.piezas[p.n] || []) {
        const [x, z] = rq(c[0], c[2], p.r);
        const sw = p.r % 2 ? [c[5], c[3]] : [c[3], c[5]];
        out.push([p.x + x, (p.y || 0) + c[1], p.z + z, sw[0], c[4], sw[1]]);
    }
    return out;
}

/** Las anclas de un tipo de una pieza puesta, en el marco de la base. */
function anclasDe(p, tipo) {
    const out = [];
    for (const a of ((KIT.anclas[p.n] || {})[tipo]) || []) {
        const [x, z] = rq(a[0], a[2], p.r);
        const resto = a.slice(3);
        if (tipo === 'puerta') resto[0] = (resto[0] + p.r) % 4;
        out.push([p.x + x, (p.y || 0) + a[1], p.z + z, ...resto]);
    }
    return out;
}

// ------------------------------------------------------------
//  Ocupacion: una rejilla de PASO_OCUPA metros sobre la cubierta
// ------------------------------------------------------------

class Ocupa {
    constructor(radio) {
        this.radio = radio;
        this.n = Math.ceil((2 * radio) / PASO_OCUPA) + 1;
        this.c = new Uint8Array(this.n * this.n);
    }

    idx(x, z) {
        const i = Math.floor((x + this.radio) / PASO_OCUPA);
        const j = Math.floor((z + this.radio) / PASO_OCUPA);
        if (i < 0 || j < 0 || i >= this.n || j >= this.n) return -1;
        return j * this.n + i;
    }

    /** ¿Esta libre el rectangulo centrado en (x, z) de medidas (w, d) mas `holgura`? */
    libre(x, z, w, d, holgura, radioMax) {
        const x0 = x - w / 2 - holgura, x1 = x + w / 2 + holgura;
        const z0 = z - d / 2 - holgura, z1 = z + d / 2 + holgura;
        for (const [cx, cz] of [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]) {
            if (Math.hypot(cx, cz) > radioMax) return false;
        }
        for (let px = x0; px <= x1 + 1e-6; px += PASO_OCUPA) {
            for (let pz = z0; pz <= z1 + 1e-6; pz += PASO_OCUPA) {
                const k = this.idx(px, pz);
                if (k < 0 || this.c[k]) return false;
            }
        }
        return true;
    }

    marca(x, z, w, d, v = 1) {
        for (let px = x - w / 2; px <= x + w / 2 + 1e-6; px += PASO_OCUPA / 2) {
            for (let pz = z - d / 2; pz <= z + d / 2 + 1e-6; pz += PASO_OCUPA / 2) {
                const k = this.idx(px, pz);
                if (k >= 0) this.c[k] = Math.max(this.c[k], v);
            }
        }
    }
}

/** El giro que deja el frente (-Z canonico) de una pieza en (x, z) mirando hacia (hx, hz). */
function giroHacia(x, z, hx, hz) {
    const dx = hx - x, dz = hz - z;
    // Frente tras girar r: rq(0, -1, r) = (0,-1) (1,0) (0,1) (-1,0)
    if (Math.abs(dx) > Math.abs(dz)) return dx > 0 ? 1 : 3;
    return dz < 0 ? 0 : 2;
}

// ------------------------------------------------------------
//  El generador
// ------------------------------------------------------------

/**
 * El plano de una base. `opciones.arquetipo` y `opciones.faccion` fuerzan
 * uno; si no, salen de la semilla.
 */
function genera(semilla, opciones = {}) {
    const azar = rng(semilla);
    // La cota del terreno bajo (x, z) en el marco de la base. Sin planeta
    // (bancos, pruebas) el suelo es el plano y = 0.
    const suelo = opciones.suelo || (() => 0);
    const arquetipo = opciones.arquetipo || elige(azar, LISTA_ARQUETIPOS);
    const A = ARQUETIPOS[arquetipo];
    const faccion = opciones.faccion || elige(azar, LISTA_FACCIONES);
    const F = FACCIONES[faccion];

    // El recinto: un rectangulo de muro de medio lado (mx, mz), a tramos de 10 m, con alguna
    // esquina recortada (el contorno en escalon de las laminas). Ver `contorno`.
    const mx = 10 * Math.round(entre(azar, 6.0, 9.4));
    const mz = 10 * Math.round(entre(azar, 6.0, 9.4));
    const muescas = [];
    for (let c = 0; c < 4; c++) {
        muescas.push(azar() < 0.45 ? [10 * (2 + Math.floor(azar() * 2)), 10 * (2 + Math.floor(azar() * 2))] : [0, 0]);
    }
    const poli = contorno(mx, mz, muescas);
    const radio = Math.hypot(mx, mz) + 18;
    const ocupa = new Ocupa(radio);
    const piezas = [];
    const pon = (n, x, z, r, y = 0, extra = null) => {
        const p = { n, x: +x.toFixed(2), z: +z.toFixed(2), r: ((r % 4) + 4) % 4 };
        if (y) p.y = +y.toFixed(2);
        if (extra) Object.assign(p, extra);
        piezas.push(p);
        return p;
    };
    const dentro = (x, z, m = 0) => dentroDe(poli, x, z, m);
    const cabe = (n, x, z, r, holgura = HOLGURA) => {
        const [w, d] = huella(n, r);
        // Dentro del muro (con pasillo de ronda) y sin pisar nada
        const a = w / 2 + 6, b = d / 2 + 6;
        if (!dentro(x, z) || !dentro(x - a, z - b) || !dentro(x + a, z - b) || !dentro(x + a, z + b) || !dentro(x - a, z + b)) return false;
        return ocupa.libre(x, z, w, d, holgura, radio);
    };
    // Los modulos pequeños se ponen en hilera (los bloques habitacionales de la lamina 1): 1-3 copias al lado.
    const edificios = [];
    const HILERA = { bd_hab_modulo: 0.75, bd_bunker_municion: 0.5, bd_hospital: 0.3, bd_tanques: 0.3, bd_hidroponia: 0.5, bd_almacen: 0.25 };
    const hilera = (p) => {
        if (!(azar() < (HILERA[p.n] || 0))) return;
        const [w, d] = huella(p.n, p.r);
        // A lo largo de la fachada (perpendicular al frente)
        const [fx, fz] = rq(1, 0, p.r);
        const paso = (Math.abs(fx) > 0.5 ? w : d) + 3;
        const s = azar() < 0.5 ? -1 : 1;
        const n = 1 + Math.floor(azar() * 3);
        for (let i = 1; i <= n; i++) {
            const x = p.x + fx * paso * i * s, z = p.z + fz * paso * i * s;
            if (!cabe(p.n, x, z, p.r, 1.5)) break;
            edificios.push(pon(p.n, x, z, p.r));
            ocupaPieza(p.n, x, z, p.r);
        }
    };
    const ocupaPieza = (n, x, z, r, v = 1) => {
        const [w, d] = huella(n, r);
        ocupa.marca(x, z, w, d, v);
    };

    // 1. El heroe, en el centro (un poco desplazado), con la compuerta hacia un lado.
    const heroe = elige(azar, A.heroes);
    const hr = Math.floor(azar() * 4);
    const hx = Math.round(entre(azar, -0.15, 0.15) * mx);
    const hz = Math.round(entre(azar, -0.15, 0.15) * mz);
    const pHeroe = pon(heroe, hx, hz, hr);
    ocupaPieza(heroe, hx, hz, hr);
    const puerta = anclasDe(pHeroe, 'puerta')[0];
    // Delante de la compuerta, una explanada libre de 14 m
    {
        const [fx, fz] = rq(0, -1, hr);
        ocupa.marca(puerta[0] + fx * 8, puerta[2] + fz * 8, 12, 12, 2);
    }

    // 2. Los radios: grupos de edificios que salen del heroe hacia el muro.
    const nRadios = 3 + Math.floor(azar() * 4);
    const fase = azar() * Math.PI * 2;
    const usados = new Set();
    for (let k = 0; k < nRadios; k++) {
        const ang = fase + (k + entre(azar, -0.25, 0.25)) * (2 * Math.PI / nRadios);
        const ux = Math.cos(ang), uz = Math.sin(ang);
        let d = 30 + azar() * 8;
        let fallos = 0;
        while (fallos < 6) {
            let n = eligePeso(azar, A.edificios);
            if (A.unicos.includes(n) && usados.has(n)) n = 'bd_hab_modulo';
            const lado = (azar() < 0.5 ? -1 : 1) * entre(azar, 0, 9);
            const x = hx + ux * d - uz * lado;
            const z = hz + uz * d + ux * lado;
            const r = giroHacia(x, z, hx + ux * (d - 20) - uz * lado, hz + uz * (d - 20) + ux * lado);
            const [w, dd] = huella(n, r);
            const xs = Math.round(x), zs = Math.round(z);
            if (cabe(n, xs, zs, r)) {
                const p = pon(n, xs, zs, r);
                ocupaPieza(n, xs, zs, r);
                usados.add(n);
                edificios.push(p);
                hilera(p);
                d += Math.max(w, dd) * 0.5 + entre(azar, 8, 14);
                fallos = 0;
            } else {
                d += 4;
                fallos++;
            }
            if (d > Math.max(mx, mz)) break;
        }
    }
    // Relleno: lo que falte para que no quede hueco, al azar dentro del muro.
    for (let i = 0; i < 300 && edificios.length < 16 + nRadios * 3; i++) {
        const n = eligePeso(azar, A.edificios);
        if (A.unicos.includes(n) && usados.has(n)) continue;
        const x = Math.round(entre(azar, -mx + 12, mx - 12));
        const z = Math.round(entre(azar, -mz + 12, mz - 12));
        const r = giroHacia(x, z, hx, hz);
        if (!cabe(n, x, z, r)) continue;
        const p = pon(n, x, z, r);
        edificios.push(p);
        ocupaPieza(n, x, z, r);
        usados.add(n);
        hilera(p);
    }

    // 3. Plataformas de aterrizaje (decorado: con los antiaereos nadie aterriza aqui)
    const nPlat = A.plataformas[0] + Math.floor(azar() * (A.plataformas[1] - A.plataformas[0] + 1));
    const plataformas = [];
    for (let i = 0; i < 200 && plataformas.length < nPlat; i++) {
        const x = Math.round(entre(azar, -mx + 16, mx - 16));
        const z = Math.round(entre(azar, -mz + 16, mz - 16));
        if (!cabe('bd_plataforma', x, z, 0, 3)) continue;
        const p = pon('bd_plataforma', x, z, 0);
        ocupaPieza('bd_plataforma', x, z, 0);
        plataformas.push(p);
        // Una cañonera o un blindado aparcado encima
        const v = azar();
        if (v < 0.55) pon('bd_canonera', x, z, Math.floor(azar() * 4), 0.62, { sobre: p });
        else if (v < 0.8) pon('bd_apc', x, z, Math.floor(azar() * 4), 0.62, { sobre: p });
    }

    // 4. Tuberias del heroe a algunos edificios (en L, a tramos de 10 m)
    const tuberias = [];
    for (const e of edificios) {
        if (azar() > A.tuberias) continue;
        tiraTuberia(pHeroe, e, ocupa, pon, tuberias, dentro);
    }

    // 5. Pasarelas elevadas entre pares de edificios cercanos (solo las patas son solidas)
    for (let i = 0; i < edificios.length; i++) {
        if (azar() > A.pasarelas) continue;
        const a = edificios[i];
        let mejor = null, md = Infinity;
        for (const b of edificios) {
            if (b === a) continue;
            const dd = Math.hypot(b.x - a.x, b.z - a.z);
            if (dd < md && dd < 60) { md = dd; mejor = b; }
        }
        if (mejor) tiraPasarela(a, mejor, ocupa, pon);
    }

    // 6. El muro perimetral, sus bastiones, portones y brechas
    const muro = construyeMuro(azar, A, poli, pon, ocupa);

    // 7. Defensas: lanzadores antiaereos, torres de vigia, torretas, radares
    const vls = [];
    const nVls = A.vls[0] + Math.floor(azar() * (A.vls[1] - A.vls[0] + 1));
    const candVls = [];
    for (let i = 0; i < 400; i++) {
        // Repartidos: la mitad pegados al muro por dentro, el resto cerca del heroe
        const cerca = i % 2 === 1;
        let x, z;
        if (cerca) {
            const a = azar() * Math.PI * 2;
            const r = entre(azar, 22, 38);
            x = hx + Math.cos(a) * r;
            z = hz + Math.sin(a) * r;
        } else {
            const a = elige(azar, muro.aristas);
            const t = entre(azar, 0.15, 0.85);
            x = a.x0 + (a.x1 - a.x0) * t + a.dentro[0] * 10;
            z = a.z0 + (a.z1 - a.z0) * t + a.dentro[1] * 10;
        }
        candVls.push([Math.round(x), Math.round(z)]);
    }
    // Dos pasadas: la primera los reparte bien; la segunda, si faltan, se conforma con menos hueco.
    for (const [sep, holg] of [[28, 2.5], [16, 1.0]]) for (const [x, z] of candVls) {
        if (vls.length >= nVls) break;
        if (vls.some((v) => Math.hypot(v.x - x, v.z - z) < sep)) continue;
        if (!cabe('bd_vls', x, z, 0, holg)) continue;
        const r = Math.floor(azar() * 4);
        const p = pon('bd_vls', x, z, r);
        ocupaPieza('bd_vls', x, z, r);
        vls.push(p);
    }
    // Torres de vigia: junto a los portones y en esquinas sin bastion alto
    const torres = [];
    for (const g of muro.portones) {
        const [ix, iz] = g.dentro;
        for (const s of [-1, 1]) {
            const x = Math.round(g.x + ix * 9 + g.tx * s * 9);
            const z = Math.round(g.z + iz * 9 + g.tz * s * 9);
            if (cabe('bd_torre_vigia', x, z, 0, 1.5)) {
                torres.push(pon('bd_torre_vigia', x, z, g.r));
                ocupaPieza('bd_torre_vigia', x, z, 0);
                break;
            }
        }
        // Torreta pesada mirando afuera, al otro lado
        const x = Math.round(g.x + ix * 7 - g.tx * 8);
        const z = Math.round(g.z + iz * 7 - g.tz * 8);
        if (cabe('bd_torreta_railgun', x, z, 0, 1.5)) {
            pon('bd_torreta_railgun', x, z, g.r);
            ocupaPieza('bd_torreta_railgun', x, z, 0);
        }
    }
    for (let i = 0; i < 80 && torres.length < muro.portones.length + 3; i++) {
        const v = elige(azar, poli);
        const x = Math.round(v[0] * 0.82 + entre(azar, -6, 6));
        const z = Math.round(v[1] * 0.82 + entre(azar, -6, 6));
        if (!cabe('bd_torre_vigia', x, z, 0, 2)) continue;
        if (torres.some((t) => Math.hypot(t.x - x, t.z - z) < 30)) continue;
        torres.push(pon('bd_torre_vigia', x, z, giroHacia(x, z, x * 2, z * 2)));
        ocupaPieza('bd_torre_vigia', x, z, 0);
    }
    for (const n of ['bd_inhibidor', 'bd_parabolicas', 'bd_parabolicas', 'bd_generador']) {
        for (let i = 0; i < 40; i++) {
            const x = Math.round(entre(azar, -mx + 10, mx - 10));
            const z = Math.round(entre(azar, -mz + 10, mz - 10));
            const r = Math.floor(azar() * 4);
            if (!cabe(n, x, z, r, 2)) continue;
            pon(n, x, z, r);
            ocupaPieza(n, x, z, r);
            break;
        }
    }

    // 8. Atrezo: contenedores, cajas, bidones, vehiculos, focos. Junto a edificios, que es donde se apila.
    const atrezo = { bd_contenedor: 4, bd_cajas: 5, bd_bidones: 4, bd_rover: 1, bd_barrera: 3, bd_foco: 2, bd_grua: arquetipo === 'industrial' ? 2 : 0.4 };
    const nAtrezo = 22 + Math.floor(azar() * 14);
    for (let i = 0, puestos = 0; i < 900 && puestos < nAtrezo; i++) {
        const n = eligePeso(azar, atrezo);
        let x, z;
        if (azar() < 0.7 && edificios.length) {
            const e = elige(azar, edificios);
            const [w, d] = huella(e.n, e.r);
            const lado = Math.floor(azar() * 4);
            const t = entre(azar, -0.5, 0.5);
            x = e.x + (lado % 2 ? (lado === 1 ? w / 2 + 5 : -w / 2 - 5) : t * w);
            z = e.z + (lado % 2 ? t * d : (lado === 0 ? -d / 2 - 5 : d / 2 + 5));
        } else {
            x = entre(azar, -mx + 10, mx - 10);
            z = entre(azar, -mz + 10, mz - 10);
        }
        x = Math.round(x);
        z = Math.round(z);
        const r = Math.floor(azar() * 4);
        if (!cabe(n, x, z, r, 1.6)) continue;
        pon(n, x, z, r);
        ocupaPieza(n, x, z, r);
        puestos++;
    }

    // 8b. Nidos de francotirador sobre algunos tejados planos (de 3 a 12 m)
    const tejados = edificios.filter((e) => ['bd_almacen', 'bd_hangar', 'bd_centro_mando', 'bd_planta_energia',
        'bd_hab_modulo', 'bd_bunker_municion', 'bd_hospital'].includes(e.n));
    for (let i = tejados.length - 1; i > 0; i--) {
        const j = Math.floor(azar() * (i + 1));
        [tejados[i], tejados[j]] = [tejados[j], tejados[i]];
    }
    for (const e of tejados.slice(0, 1 + Math.floor(azar() * 3))) {
        const techo = Math.max(...cajasDe(e).map((c) => c[1] + c[4] / 2));
        if (!(techo > 2.5 && techo < 14)) continue;
        pon('bd_nido', e.x, e.z, giroHacia(e.x, e.z, e.x * 2, e.z * 2), techo, { sobre: e });
    }

    // 9. Cada pieza, a la cota del terreno (ver `asienta`); las cajas solidas
    // de todo, con lo que levantan sobre el suelo que pisan; y los guardias.
    asienta(piezas, suelo);
    const solidos = [];
    for (const p of piezas) {
        for (const c of cajasDe(p)) {
            c.push(+(c[1] - c[4] / 2 - suelo(c[0], c[2])).toFixed(2));
            solidos.push(c);
        }
    }
    const guardias = ponGuardias(azar, F, piezas, solidos, muro, mx, mz, dentro, suelo);
    const puertaF = anclasDe(pHeroe, 'puerta')[0];

    // Lo que anima el cliente, ya resuelto: humo, focos de luz, radares
    const humos = [];
    const luces = [];
    const giran = [];
    for (const p of piezas) {
        for (const a of anclasDe(p, 'humo')) humos.push(a.slice(0, 3));
        for (const a of anclasDe(p, 'luz')) luces.push(a);
        for (const a of anclasDe(p, 'gira')) giran.push(a);
    }

    const desc = {
        semilla,
        arquetipo,
        nombre: A.nombre,
        faccion,
        faccionNombre: F.nombre,
        acento: F.acento,
        radio: +radio.toFixed(1),
        muro: { mx, mz, contorno: poli },
        heroe,
        puerta: { x: +puertaF[0].toFixed(2), y: +puertaF[1].toFixed(2), z: +puertaF[2].toFixed(2), lado: puertaF[3] },
        piezas,
        vls: vls.map((p, i) => ({ id: 'vls' + i, x: p.x, y: +((p.y || 0) + 2.75).toFixed(2), z: p.z, r: p.r })),
        guardias,
        humos,
        luces,
        giran,
    };
    Object.defineProperty(desc, '_solidos', { value: solidos, enumerable: false });
    return desc;
}

// Las piezas con puerta o porton se asientan a la cota de su FACHADA: la
// puerta queda a ras de suelo aunque el terreno suba o baje detras. El resto,
// a la media de su huella.
const CON_FACHADA = new Set(['bd_hab_modulo', 'bd_hospital', 'bd_bunker_municion', 'bd_hangar', 'bd_centro_mando',
    'bd_almacen', 'bd_planta_energia', 'bd_cupula_bioma', 'bd_muro_porton']);

/**
 * Pone cada pieza a la altura del terreno que pisa (y), y apunta en `cim`
 * cuanto zocalo de hormigon necesita por debajo para no quedar flotando
 * donde el terreno baja: de la cota de la pieza hasta el punto mas bajo de su
 * huella, mas medio metro enterrado. Lo que va encima de otra pieza (`sobre`:
 * la cañonera en su plataforma, el nido en su tejado) sube con ella.
 */
function asienta(piezas, suelo) {
    for (const p of piezas) {
        if (p.sobre) continue;
        const h = KIT.huellas[p.n] || [2, 2];
        const pts = [[0, 0], [-h[0] / 2, -h[1] / 2], [h[0] / 2, -h[1] / 2], [h[0] / 2, h[1] / 2], [-h[0] / 2, h[1] / 2]]
            .map(([a, b]) => { const [x, z] = rq(a, b, p.r); return suelo(p.x + x, p.z + z); });
        let g;
        if (CON_FACHADA.has(p.n) || p.n.startsWith('bd_heroe')) {
            const [fx, fz] = rq(0, -h[1] / 2, p.r);
            g = suelo(p.x + fx, p.z + fz);
        } else {
            g = pts.reduce((s, v) => s + v, 0) / pts.length;
        }
        const bajo = Math.min(...pts);
        p.y = +(g - 0.12 + (p.y || 0)).toFixed(2);
        if (g - bajo > 0.25) p.cim = +(g - bajo + 0.6).toFixed(2);
        else delete p.cim;
        p._g = g;
    }
    for (const p of piezas) {
        if (!p.sobre) continue;
        p.y = +(p.sobre.y + (p.y || 0)).toFixed(2);
        delete p.sobre;
    }
    for (const p of piezas) delete p._g;
}

// ------------------------------------------------------------
//  Tuberias y pasarelas
// ------------------------------------------------------------

/** Tuberia en L de `a` a `b` a tramos de 10 m (bd_tuberia_recta) con un codo (bd_tuberia_codo). */
function tiraTuberia(a, b, ocupa, pon, lista, dentro) {
    // Sale del lado del heroe que mira a b, corre en X y luego en Z
    const sx = Math.sign(b.x - a.x) || 1;
    const sz = Math.sign(b.z - a.z) || 1;
    const [wa, da] = huella(a.n, a.r);
    const [wb, db] = huella(b.n, b.r);
    const x0 = a.x + sx * (wa / 2 + 5);
    const zFila = a.z + sz * Math.min(da / 2 - 3, 6);
    const xCodo = b.x;
    const z1 = b.z - sz * (db / 2 + 2);
    const tramosX = Math.floor(Math.abs(xCodo - x0) / 10);
    const tramosZ = Math.floor(Math.abs(z1 - zFila) / 10);
    if (tramosX < 1 || tramosZ < 1) return;
    const cand = [];
    for (let i = 0; i < tramosX; i++) cand.push(['bd_tuberia_recta', x0 + sx * (i * 10 + 5), zFila, 1]);
    const xc = x0 + sx * (tramosX * 10 + 2.5);
    // El codo canonico une N con O; girado para unir el tramo que llega en X con el que sale en Z.
    const rCodo = sx > 0 ? (sz > 0 ? 3 : 0) : (sz > 0 ? 2 : 1);
    cand.push(['bd_tuberia_codo', xc, zFila, rCodo]);
    for (let j = 0; j < tramosZ - 1; j++) cand.push(['bd_tuberia_recta', xc, zFila + sz * (j * 10 + 7.5), 0]);
    for (const [n, x, z, r] of cand) {
        const [w, d] = huella(n, r);
        if (!dentro(x, z, Math.max(w, d) / 2 + 6)) return;
        if (!ocupa.libre(x, z, w, d, 0.5, ocupa.radio)) return;
    }
    for (const [n, x, z, r] of cand) {
        lista.push(pon(n, x, z, r));
        const [w, d] = huella(n, r);
        ocupa.marca(x, z, w, d);
    }
}

/** Pasarela recta (en X o en Z) entre dos edificios, a tramos de 10 m. */
function tiraPasarela(a, b, ocupa, pon) {
    const enX = Math.abs(b.x - a.x) > Math.abs(b.z - a.z);
    const [wa, da] = huella(a.n, a.r);
    const [wb, db] = huella(b.n, b.r);
    const s = enX ? Math.sign(b.x - a.x) : Math.sign(b.z - a.z);
    const desde = enX ? a.x + s * wa / 2 : a.z + s * da / 2;
    const hasta = enX ? b.x - s * wb / 2 : b.z - s * db / 2;
    const n = Math.floor(Math.abs(hasta - desde) / 10);
    if (n < 1 || n > 4) return;
    const fijo = enX ? (a.z + b.z) / 2 : (a.x + b.x) / 2;
    const cand = [];
    for (let i = 0; i < n; i++) {
        const t = desde + s * (Math.abs(hasta - desde) - n * 10) / 2 + s * (i * 10 + 5);
        cand.push(enX ? [t, fijo, 1] : [fijo, t, 0]);
    }
    // Las patas pisan suelo: solo se comprueba donde van (a 4,5 m de cada lado del centro del tramo)
    for (const [x, z, r] of cand) {
        for (const k of [-4.5, 4.5]) {
            const [px, pz] = rq(0, k, r);
            if (!ocupa.libre(x + px, z + pz, 2.6, 0.6, 0.6, ocupa.radio)) return;
        }
    }
    for (const [x, z, r] of cand) {
        pon('bd_pasarela', x, z, r);
        for (const k of [-4.5, 4.5]) {
            const [px, pz] = rq(0, k, r);
            ocupa.marca(x + px, z + pz, 2.6, 0.6);
        }
    }
}

// ------------------------------------------------------------
//  El muro
// ------------------------------------------------------------

/**
 * El contorno del muro: los vertices del rectangulo de medio lado (mx, mz)
 * en el sentido de las agujas visto desde arriba (N es -z), con las
 * esquinas que tengan muesca [a, b] recortadas en escalon. Todas las
 * aristas son multiplos de 10 m (los tramos de muro).
 */
function contorno(mx, mz, muescas) {
    const v = [];
    const [no, ne, se, so] = muescas;
    if (no[0]) v.push([-mx, -mz + no[1]], [-mx + no[0], -mz + no[1]], [-mx + no[0], -mz]); else v.push([-mx, -mz]);
    if (ne[0]) v.push([mx - ne[0], -mz], [mx - ne[0], -mz + ne[1]], [mx, -mz + ne[1]]); else v.push([mx, -mz]);
    if (se[0]) v.push([mx, mz - se[1]], [mx - se[0], mz - se[1]], [mx - se[0], mz]); else v.push([mx, mz]);
    if (so[0]) v.push([-mx + so[0], mz], [-mx + so[0], mz - so[1]], [-mx, mz - so[1]]); else v.push([-mx, mz]);
    return v;
}

/** ¿Esta (x, z) dentro del contorno, a `m` metros o mas de cualquier arista? */
function dentroDe(poli, x, z, m = 0) {
    let dentro = false;
    for (let i = 0, j = poli.length - 1; i < poli.length; j = i++) {
        const [xi, zi] = poli[i], [xj, zj] = poli[j];
        if ((zi > z) !== (zj > z) && x < ((xj - xi) * (z - zi)) / (zj - zi) + xi) dentro = !dentro;
    }
    if (!dentro || m <= 0) return dentro;
    for (let i = 0, j = poli.length - 1; i < poli.length; j = i++) {
        const [x0, z0] = poli[j], [x1, z1] = poli[i];
        const lx = Math.max(Math.min(x0, x1), Math.min(Math.max(x0, x1), x));
        const lz = Math.max(Math.min(z0, z1), Math.min(Math.max(z0, z1), z));
        if (Math.hypot(x - lx, z - lz) < m) return false;
    }
    return true;
}

function construyeMuro(azar, A, poli, pon, ocupa) {
    const portones = [];
    const brechas = [];
    const aristas = [];
    const parcial = A.muro === 'barreras';
    for (let k = 0; k < poli.length; k++) {
        const [x0, z0] = poli[k];
        const [x1, z1] = poli[(k + 1) % poli.length];
        const tx = Math.sign(x1 - x0), tz = Math.sign(z1 - z0);
        // Avanzar en +x es rot 0 (cara exterior a -z), +z rot 1, -x rot 2, -z rot 3
        const rot = tx > 0 ? 0 : tz > 0 ? 1 : tx < 0 ? 2 : 3;
        aristas.push({ x0, z0, x1, z1, tx, tz, rot, dentro: rq(0, 1, rot), largo: Math.hypot(x1 - x0, z1 - z0) });
    }
    // Portones: 1-3, en aristas de 30 m o mas, nunca en el primer ni el ultimo tramo
    const largas = aristas.map((a, i) => i).filter((i) => aristas[i].largo >= 30);
    const nPortones = Math.min(largas.length, 1 + Math.floor(azar() * 3));
    const conPorton = new Set();
    while (conPorton.size < nPortones) conPorton.add(elige(azar, largas));
    for (let k = 0; k < aristas.length; k++) {
        const a = aristas[k];
        const n = Math.round(a.largo / 10);
        const iPorton = conPorton.has(k) ? 1 + Math.floor(azar() * (n - 2)) : -1;
        const probBrecha = parcial ? 0.35 : 0.06;
        for (let i = 0; i < n; i++) {
            const x = a.x0 + a.tx * (i * 10 + 5);
            const z = a.z0 + a.tz * (i * 10 + 5);
            if (i === iPorton) {
                pon('bd_muro_porton', x, z, a.rot);
                portones.push({ x, z, r: a.rot, dentro: a.dentro, tx: a.tx, tz: a.tz });
                ocupa.marca(x + a.dentro[0] * 8, z + a.dentro[1] * 8, 10, 10, 2);
                continue;
            }
            if (azar() < probBrecha) {
                // Brecha: el muro se vino abajo; quedan un par de barreras tiradas
                brechas.push({ x, z, dentro: a.dentro });
                if (azar() < 0.6) pon('bd_barrera', x + a.tx * 2 + a.dentro[0] * 2, z + a.tz * 2 + a.dentro[1] * 2, (a.rot + 1) % 4);
                continue;
            }
            pon('bd_muro', x, z, a.rot);
        }
        // El pasillo de ronda queda libre
        const cx = (a.x0 + a.x1) / 2 + a.dentro[0] * 3, cz = (a.z0 + a.z1) / 2 + a.dentro[1] * 3;
        ocupa.marca(cx, cz, Math.abs(a.x1 - a.x0) + 6, Math.abs(a.z1 - a.z0) + 6);
    }
    for (const [x, z] of poli) pon('bd_muro_esquina', x, z, 0);
    return { portones, brechas, aristas };
}

// ------------------------------------------------------------
//  Guardias
// ------------------------------------------------------------

/** ¿Pasa el segmento a-b (en planta) lejos de todas las cajas solidas que tocan el suelo? */
function segmentoLibre(solidos, ax, az, bx, bz, hueco = HUECO_RUTA) {
    const pasos = Math.max(2, Math.ceil(Math.hypot(bx - ax, bz - az) / 1.0));
    for (let i = 0; i <= pasos; i++) {
        const t = i / pasos;
        if (!puntoLibre(solidos, ax + (bx - ax) * t, az + (bz - az) * t, hueco)) return false;
    }
    return true;
}

function puntoLibre(solidos, x, z, hueco = HUECO_RUTA) {
    for (const c of solidos) {
        // Lo que queda por encima de la cabeza (pasarelas, tejados) no estorba:
        // c[6] es lo que levanta la caja sobre el terreno que pisa.
        if ((c[6] !== undefined ? c[6] : c[1] - c[4] / 2) > 1.8) continue;
        if (Math.abs(x - c[0]) < c[3] / 2 + hueco && Math.abs(z - c[2]) < c[5] / 2 + hueco) return false;
    }
    return true;
}

function ponGuardias(azar, F, piezas, solidos, muro, mx, mz, dentro, suelo) {
    const guardias = [];
    let n = 0;
    const nuevo = (tipo, x, y, z, extra = {}) => {
        const g = Object.assign({
            id: 'g' + (n++),
            tipo,
            x: +x.toFixed(2), y: +y.toFixed(2), z: +z.toFixed(2),
            atuendo: tipo === 'francotirador' ? 'Francotirador' : elige(azar, F.atuendos),
            arma: tipo === 'francotirador' ? 'rifle_precision' : elige(azar, F.armas),
            mira: +(azar() * Math.PI * 2).toFixed(3),
        }, extra);
        guardias.push(g);
        return g;
    };
    // Francotiradores en los nidos (anclas `nido`) y en algun tejado alto: 2-4
    const nidos = [];
    for (const p of piezas) for (const a of anclasDe(p, 'nido')) nidos.push(a);
    for (let i = nidos.length - 1; i > 0; i--) {
        const j = Math.floor(azar() * (i + 1));
        [nidos[i], nidos[j]] = [nidos[j], nidos[i]];
    }
    for (const a of nidos.slice(0, 2 + Math.floor(azar() * 3))) nuevo('francotirador', a[0], a[1], a[2]);
    // Centinelas en los puestos (torres, bastiones, portones): la mitad o mas
    const puestos = [];
    for (const p of piezas) for (const a of anclasDe(p, 'puesto')) puestos.push(a);
    for (let i = puestos.length - 1; i > 0; i--) {
        const j = Math.floor(azar() * (i + 1));
        [puestos[i], puestos[j]] = [puestos[j], puestos[i]];
    }
    for (const a of puestos.slice(0, 5 + Math.floor(azar() * 4))) nuevo('centinela', a[0], a[1], a[2]);
    // Patrullas: rutas de ida y vuelta (`vaiven`) por puntos libres del patio, 3-5 puntos
    // unidos por tramos rectos que no rozan ninguna caja solida.
    const libres = [];
    for (let x = -mx + 8; x <= mx - 8; x += 5) {
        for (let z = -mz + 8; z <= mz - 8; z += 5) {
            if (dentro(x, z, 5) && puntoLibre(solidos, x, z)) libres.push([x, z]);
        }
    }
    const nPatrullas = 4 + Math.floor(azar() * 3);
    const usadosP = new Set();
    for (let k = 0; k < nPatrullas && libres.length; k++) {
        for (let intento = 0; intento < 40; intento++) {
            const i0 = Math.floor(azar() * libres.length);
            if (usadosP.has(i0)) continue;
            const ruta = [libres[i0]];
            const largo = 3 + Math.floor(azar() * 3);
            for (let paso = 1; paso < largo; paso++) {
                const [ax, az] = ruta[ruta.length - 1];
                const prev = ruta.length > 1 ? ruta[ruta.length - 2] : null;
                const cands = [];
                for (const q of libres) {
                    const dd = Math.hypot(q[0] - ax, q[1] - az);
                    if (dd < 12 || dd > 40) continue;
                    if (prev && Math.hypot(q[0] - prev[0], q[1] - prev[1]) < 10) continue;
                    cands.push(q);
                }
                let puesto = false;
                for (let t = 0; t < 12 && cands.length; t++) {
                    const q = cands[Math.floor(azar() * cands.length)];
                    if (segmentoLibre(solidos, ax, az, q[0], q[1])) {
                        ruta.push(q);
                        puesto = true;
                        break;
                    }
                }
                if (!puesto) break;
            }
            if (ruta.length < 2) continue;
            usadosP.add(i0);
            const r = ruta.map(([x, z]) => [x, z]);
            nuevo('patrulla', r[0][0], suelo(r[0][0], r[0][1]), r[0][1], { ruta: r, vaiven: true });
            if (azar() < 0.4) nuevo('patrulla', r[0][0], suelo(r[0][0], r[0][1]), r[0][1], { ruta: r, vaiven: true, desfase: 2.2 });
            break;
        }
    }
    // Uno de guardia en cada porton
    for (const g of muro.portones) {
        const x = g.x + g.dentro[0] * 4 + g.tx * 4;
        const z = g.z + g.dentro[1] * 4 + g.tz * 4;
        if (puntoLibre(solidos, x, z, 0.5)) nuevo('centinela', x, suelo(x, z), z);
    }
    // Dos en la compuerta del interior
    return guardias;
}

/** Las cajas solidas de una base ya generada (las del kit, puestas). */
function solidosDe(desc) {
    if (desc._solidos) return desc._solidos;
    const out = [];
    for (const p of desc.piezas) for (const c of cajasDe(p)) out.push(c);
    Object.defineProperty(desc, '_solidos', { value: out, enumerable: false });
    return out;
}

module.exports = {
    ARQUETIPOS,
    LISTA_ARQUETIPOS,
    FACCIONES,
    KIT,
    genera,
    contorno,
    dentroDe,
    cajasDe,
    anclasDe,
    huella,
    rq,
    rng,
    solidosDe,
    puntoLibre,
    segmentoLibre,
};
