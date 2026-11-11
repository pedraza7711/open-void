/**
 * EL TIROTEO EN UNA BASE DEL DESIERTO PARA EL TRAILER (client/tests/trailer.gd, ESCENA=fps_base)
 *
 * Simula con la IA de verdad de los guardias (server/base_ia.js) a un piloto que se acerca a una
 * base: le ven, salta la alarma, le disparan, y el contesta a rafagas al guardia que tenga a la
 * vista (con la misma cuenta de impactos y de daño que el servidor). Devuelve lo que el servidor
 * le habria mandado (s_base_zona, s_base_estado a 10 Hz, s_mano_disparo de los guardias,
 * s_base_cae, s_base_alarma, s_npc_grito, s_pie_salud) como GUION de la animatica, por donde iba
 * el piloto y a quien apuntaba en cada rafaga (para la camara), en el marco de la base.
 *
 *   const r = require('./_guion_base').simula(base);
 *   // r = { guion, piloto: [[t, x, y, z]], rafagas: [{t0, t1, id, tiros: [t...]}], guardias: {id: [[t,x,y,z]]}, marcas }
 */
const BaseIA = require('../base_ia');
const BasesMundo = require('../bases_mundo');
const Armas = require('../armas_mano');

const HZ = 10;
const DT = 1 / HZ;

function azar(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

function simula(base, opciones = {}) {
    const rnd = azar(opciones.semilla || 11);
    const realRandom = Math.random;
    Math.random = rnd;      // la IA tira de Math.random en algun sitio: que sea siempre la misma pelea
    const t0 = 3_000_000;
    const plano = BasesMundo.plano(base);
    const inst = BaseIA.crea(base, plano, BasesMundo.sueloDe(base));
    BaseIA.prepara(inst);
    const suelo = inst.suelo;
    const arma = opciones.arma || 'rifle_pulsos';
    const def = Armas.ARMAS[arma];
    const guion = [];
    const piloto = [];
    const guardias = {};
    const rafagas = [];
    const marcas = { alarma: -1, bajas: [], impactos: 0 };
    // Desde fuera, por el lado de +x (por donde el banco deja la nave), hacia el centro.
    const dir = opciones.dir || { x: 1, z: 0 };
    const d0 = opciones.desde || 70, d1 = opciones.hasta || 38;
    const p = { id: 'yo', x: dir.x * d0, y: 0, z: dir.z * d0, moviendose: true, agacha: false };
    p.y = suelo(p.x, p.z);
    let salud = 100;
    let rafaga = null;
    let proxima = 0;
    const DUR = opciones.duracion || 22;
    const id = (base.id);
    const r3 = (v) => Number(v.toFixed(3));
    try {
        guion.push({ t: 0, senal: 'base_zona', d: { type: 's_base_zona', dentro: true, baseId: id, nombre: plano.nombre || 'Base',
            salud, bolsas: [], alarma: false, guardias: BaseIA.paraCliente(inst) } });
        for (let k = 0; k <= DUR * HZ; k++) {
            const t = k * DT;
            const ahora = t0 + t * 1000;
            // --- el piloto: avanza hasta d1 y alli aguanta; agachado al recargar ---
            const dist = Math.hypot(p.x, p.z);
            p.moviendose = false;
            if (dist > d1 && marcas.alarma < 0) {
                const v = 3.2 * DT;
                p.x -= dir.x * v; p.z -= dir.z * v;
                p.y = suelo(p.x, p.z);
                p.moviendose = true;
            }
            p.agacha = !rafaga && marcas.alarma >= 0 && t < proxima;
            // --- sus rafagas: al guardia vivo mas cercano que se vea ---
            const sucesos = [];
            if (marcas.alarma >= 0 && !rafaga && t >= proxima) {
                let blanco = null, db = Infinity;
                for (const g of BaseIA.vivos(inst)) {
                    const dd = Math.hypot(g.x - p.x, g.z - p.z);
                    if (dd < db && dd < def.alcance * 1.3 && BaseIA.aLaVista(inst, { x: p.x, y: p.y + Armas.OJOS, z: p.z },
                        { x: g.x, y: g.y + (g.agachado ? 0.7 : 1.15), z: g.z })) { blanco = g; db = dd; }
                }
                if (blanco) rafaga = { t0: t, id: blanco.id, tiros: [], n: 0 };
                else proxima = t + 0.5;
            }
            if (rafaga && (t - rafaga.t0) >= rafaga.n * def.cadencia * 1.5 && rafaga.n < 7) {
                const g = BaseIA.prepara(inst).get(rafaga.id);
                if (g && g.salud > 0) {
                    const o = { x: p.x, y: p.y + Armas.OJOS, z: p.z };
                    const c = { x: g.x, y: g.y + (g.agachado ? 0.7 : 1.15), z: g.z };
                    let dx = c.x - o.x, dy = c.y - o.y, dz = c.z - o.z;
                    const l = Math.hypot(dx, dy, dz);
                    const e = 0.012;
                    dx = dx / l + (rnd() - 0.5) * e; dy = dy / l + (rnd() - 0.5) * e; dz = dz / l + (rnd() - 0.5) * e;
                    const ld = Math.hypot(dx, dy, dz);
                    const d = { x: dx / ld, y: dy / ld, z: dz / ld };
                    BaseIA.ruido(inst, p.x, p.y, p.z, arma, ahora, rnd, sucesos);
                    const imp = BaseIA.impacto(inst, o, d, def.alcance * 1.3, BaseIA.comoBlancos(inst));
                    BaseIA.cercano(inst, o, d, imp.t, ahora);
                    rafaga.tiros.push(t);
                    if (imp.que === 'persona' && imp.id.startsWith('g:')) {
                        const dano = def.dano * Armas.multZona(imp.zona, 2);
                        const r = BaseIA.dana(inst, imp.id.slice(2), dano, p, ahora, rnd, sucesos);
                        if (r.muerto) {
                            marcas.bajas.push(t);
                            guion.push({ t, senal: 'base_cae', d: { type: 's_base_cae', baseId: id, id: r.guardia.id, por: '', cabeza: !!imp.cabeza } });
                        }
                    }
                    rafaga.n++;
                } else {
                    rafaga.n = 99;
                }
            }
            if (rafaga && rafaga.n >= 7) {
                rafagas.push({ t0: rafaga.t0, t1: t, id: rafaga.id, tiros: rafaga.tiros });
                rafaga = null;
                proxima = t + 1.0 + rnd() * 0.6;
            }
            // --- los guardias ---
            const r = BaseIA.tick(inst, [p], DT, ahora, rnd);
            for (const s of sucesos.concat(r.sucesos)) {
                if (s.que === 'alarma') {
                    if (marcas.alarma < 0) { marcas.alarma = t; proxima = t + 0.8; }
                    guion.push({ t, senal: 'base_alarma', d: { type: 's_base_alarma', baseId: id, alarma: true } });
                } else if (s.que === 'grito') {
                    guion.push({ t, senal: 'npc_grito', d: { type: 's_npc_grito', base: id, gritos: [{ id: s.id, grito: s.grito, texto: s.texto }] } });
                }
            }
            for (const d of r.disparos) {
                guion.push({ t, senal: 'mano_disparo', d: { type: 's_mano_disparo', base: id, por: d.por, arma: d.arma, que: d.que,
                    id: d.id === 'yo' ? 'yo_trailer' : d.id, cabeza: !!d.cabeza,
                    o: { x: r3(d.o.x), y: r3(d.o.y), z: r3(d.o.z) }, fin: { x: r3(d.fin.x), y: r3(d.fin.y), z: r3(d.fin.z) } } });
                if (d.que === 'persona' && d.id === 'yo') {
                    marcas.impactos++;
                    salud = Math.max(22, salud - d.dano);
                    guion.push({ t, senal: 'pie_salud', d: { type: 's_pie_salud', salud, de: 'Un guardia' } });
                }
            }
            guion.push({ t, senal: 'base_estado', d: { type: 's_base_estado', baseId: id, guardias: BaseIA.paraCliente(inst), alarma: BaseIA.enAlarma(inst, ahora) } });
            piloto.push([+t.toFixed(2), r3(p.x), r3(p.y), r3(p.z), p.agacha ? 1 : 0]);
            for (const g of BaseIA.prepara(inst).values()) {
                (guardias[g.id] || (guardias[g.id] = [])).push([+t.toFixed(2), r3(g.x), r3(g.y), r3(g.z), g.salud > 0 ? 1 : 0, g.agachado ? 1 : 0]);
            }
        }
    } finally {
        Math.random = realRandom;
    }
    return { guion, piloto, rafagas, guardias, marcas, duracion: DUR };
}

module.exports = { simula };
