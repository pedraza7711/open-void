// El hangar de cada ciudad con muchos pilotos a la vez:  node server/tests/hangar_ciudad.js
//
// 12/10/2026: tres pilotos entraron por orden en el mismo hangar y despues no podian sacar la nave ("ocupado",
// "no tienes nave en este hangar") y aparecian naves encima de otras. Esto es ese caso, y el de diez.
const fs = require('fs');
const os = require('os');
const path = require('path');
// Carpeta de datos propia: el banco escribe hangares.json y no debe tocar el del juego.
const TMP = fs.mkdtempSync(path.join(os.tmpdir(), 'hangar_banco_'));
process.env.NAVES_DATA = TMP;
const H = require('../hangar_ciudad');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const S = 1000;
// Una nave de jugador: el id cambia en cada conexion, el token (la cuenta) no.
const nave = (id, token) => ({ id, token, isLanded: false, guardada: false, isOnFoot: false, landedCityId: '' });
// Lo que hace el servidor con los sucesos del tick.
function tickea(t, naves) {
    for (const s of H.tick(t)) {
        const n = naves.find((x) => x.id === s.naveId);
        if (!n) continue;
        if (s.tipo === 'guardada') n.guardada = true;
        if (s.tipo === 'sacada') n.guardada = false;
    }
}
const posa = (n, c, t) => { n.isLanded = true; n.landedCityId = c; const r = H.aterriza(c, n, t); if (r.guardarYa) n.guardada = true; return r; };

console.log('--- Una nave: aterrizar y guardarse ---');
H._reinicia();
const t0 = 1_000_000;
const A = nave('player_1', 'token_piloto_A'), B = nave('player_2', 'token_piloto_B'), C = nave('player_3', 'token_piloto_C');
const todas = [A, B, C];
comprueba('la boca empieza libre', H.estado('c1', t0).fase === 'libre');
comprueba('la primera nave tiene turno', H.reserva('c1', A, t0).ok);
comprueba('otra ciudad tiene su propia cola', H.reserva('c2', B, t0).ok);
H.retira(B);
let T = t0 + 20 * S;
comprueba('al posarse empieza su secuencia', !posa(A, 'c1', T).guardarYa && H.paraNave('c1', A, T).fase === 'espera');
comprueba('espera 1,2 s y baja', H.paraNave('c1', A, T + 1300).fase === 'baja');
comprueba('a los 6,2 s se hunde al almacen', H.paraNave('c1', A, T + 6300).fase === 'hunde');
comprueba('todavia no esta guardada mientras se hunde', !H.estaGuardada(A));
tickea(T + 9800, todas);
comprueba('a los 9,7 s queda GUARDADA', A.guardada && H.estaGuardada(A));
comprueba('la plataforma vacia vuelve (solo para su piloto)', H.paraNave('c1', A, T + 10000).fase === 'vuelve');
tickea(T + 19000, todas);
comprueba('y luego queda guardada sin fase', H.paraNave('c1', A, T + 19000).fase === 'guardada');

console.log('--- Tres pilotos, por orden, en el mismo hangar (el caso del 11/10) ---');
H._reinicia();
T = t0;
for (const n of todas) { n.isLanded = false; n.guardada = false; n.landedCityId = ''; }
const rA = H.reserva('c1', A, T), rB = H.reserva('c1', B, T + 100), rC = H.reserva('c1', C, T + 200);
comprueba('A tiene turno; B y C, en cola con su puesto', rA.ok && !rB.ok && rB.puesto === 2 && !rC.ok && rC.puesto === 3,
    JSON.stringify([rA, rB, rC]));
posa(A, 'c1', T + 10 * S);
comprueba('A se posa: B pasa a tener turno (puede ir bajando)', H.reserva('c1', B, T + 10 * S + 100).ok);
comprueba('C sigue esperando, ahora el segundo', H.reserva('c1', C, T + 10 * S + 200).puesto === 2);
comprueba('mientras A esta en la boca, B NO puede tocar la plataforma', !H.puedePosarse('c1', B, T + 12 * S));
comprueba('A en la boca: la ocupa A', H.ocupante('c1', T + 12 * S) === A.id);
comprueba('cuando A ya ha bajado a la bahia (6,2 s), B si', H.puedePosarse('c1', B, T + 16.3 * S));
posa(B, 'c1', T + 17 * S);
comprueba('B se posa: C tiene turno', H.reserva('c1', C, T + 17 * S + 100).ok);
comprueba('A y B a la vez en el hangar, cada una con su fase',
    H.paraNave('c1', A, T + 18 * S).fase === 'hunde' && H.paraNave('c1', B, T + 18 * S).fase === 'espera');
comprueba('C no se posa encima de B', !H.puedePosarse('c1', C, T + 18 * S));
posa(C, 'c1', T + 24 * S);
tickea(T + 40 * S, todas);
comprueba('las tres quedan guardadas', A.guardada && B.guardada && C.guardada
    && H.estaGuardada(A) && H.estaGuardada(B) && H.estaGuardada(C));
comprueba('la boca queda libre y la cola vacia', H.estado('c1', T + 40 * S).fase === 'libre');

console.log('--- Las tres piden la nave a la vez ---');
T = t0 + 100 * S;
const pA = H.pide('c1', A, T), pB = H.pide('c1', B, T + 200), pC = H.pide('c1', C, T + 400);
comprueba('las tres pueden pedirla: nadie espera a nadie', pA.ok && pB.ok && pC.ok, JSON.stringify([pA, pB, pC]));
comprueba('pedirla dos veces no la pide dos veces', H.pide('c1', A, T + 500).motivo === 'no_tienes_nave_guardada'
    || H.pide('c1', A, T + 500).motivo === 'ya_pedida');
comprueba('otro piloto no puede pedir la de A', H.pide('c1', nave('player_9', 'token_piloto_Z'), T).motivo === 'no_tienes_nave_guardada');
tickea(T + 9.5 * S, todas);
comprueba('las tres salen del almacen', !A.guardada && !B.guardada && !C.guardada);
tickea(T + 14 * S, todas);
comprueba('y esperan cada una a su piloto en la bahia',
    [A, B, C].every((n) => H.paraNave('c1', n, T + 14 * S).fase === 'plataforma'));
comprueba('esperando en la bahia no ocupan la boca', H.estado('c1', T + 14 * S).fase === 'libre');
const D = nave('player_4', 'token_piloto_D');
comprueba('otra nave puede aterrizar mientras', H.reserva('c1', D, T + 14 * S).ok && H.puedePosarse('c1', D, T + 14 * S));
H.retira(D);

console.log('--- Despegar por la boca, de una en una ---');
T = t0 + 200 * S;
comprueba('A sube', H.despega('c1', A, T).ok && H.paraNave('c1', A, T + 100).fase === 'sube');
const dB = H.despega('c1', B, T + 500);
comprueba('B espera unos segundos: la boca la usa A', !dB.ok && dB.motivo === 'boca_ocupada' && dB.espera > 0, JSON.stringify(dB));
comprueba('una nave que llega no se posa sobre A subiendo', !H.puedePosarse('c1', D, T + 2 * S));
A.isLanded = false; A.landedCityId = '';
H.sueltaHuerfanas((id) => todas.find((n) => n.id === id) || null, T + 5.5 * S);
comprueba('A ya arriba y suelta: aun despeja la boca unos segundos', !H.despega('c1', B, T + 6 * S).ok);
comprueba('despejada, B sube', H.despega('c1', B, T + 6 * S + H.DESPEJE_S * S + 100).ok);

H._reinicia();
const R = nave('player_20', 'token_piloto_R');
posa(R, 'c1', t0);
comprueba('recien posada y despega: sube ya arriba, sin bajar y volver', H.despega('c1', R, t0 + 500).ok
    && H.paraNave('c1', R, t0 + 600).t0 <= t0 + 500 - H.DUR.sube * S);
comprueba('y mientras, la boca sigue ocupada', !H.puedePosarse('c1', A, t0 + 1000));

console.log('--- Desconectarse y volver ---');
H._reinicia();
T = t0;
const E = nave('player_10', 'token_piloto_E');
H.reserva('c1', E, T); posa(E, 'c1', T + S);
comprueba('se desconecta a medio guardar: la nave queda en el almacen', H.sale(E, T + 3 * S) === 'c1' && H.estaGuardada(E));
comprueba('su fase se va con el: la boca queda libre', H.estado('c1', T + 3 * S).fase === 'libre');
const E2 = nave('player_57', 'token_piloto_E');
comprueba('vuelve con otro id de conexion: sabe donde esta su nave', H.ciudadDe(E2) === 'c1');
comprueba('y al posarse en la plataforma queda guardada directamente', posa(E2, 'c1', T + 60 * S).guardarYa && E2.guardada);
comprueba('la pide en el terminal con el id nuevo', H.pide('c1', E2, T + 61 * S).ok);
tickea(T + 75 * S, [E2]);
comprueba('esperandole en la bahia se desconecta: vuelve al almacen', H.sale(E2, T + 76 * S) === 'c1' && H.estaGuardada(E2));
const F = nave('player_11', 'token_piloto_F');
F.isLanded = true; F.landedCityId = 'c1';
comprueba('una nave posada en la ciudad sin fase tambien se guarda al irse', H.sale(F) === 'c1' && H.estaGuardada(F));

console.log('--- En disco: un reinicio del servidor no pierde nada ---');
H.guardaEnDisco(true);
const archivo = path.join(TMP, 'hangares.json');
const enDisco = JSON.parse(fs.readFileSync(archivo, 'utf8'));
comprueba('hangares.json tiene las naves guardadas, por piloto', enDisco.guardadas.token_piloto_E === 'c1'
    && enDisco.guardadas.token_piloto_F === 'c1', JSON.stringify(enDisco));
delete require.cache[require.resolve('../hangar_ciudad')];
const H2 = require('../hangar_ciudad');
comprueba('otro servidor lo lee al arrancar', H2.ciudadDe(nave('player_1', 'token_piloto_E')) === 'c1');

console.log('--- Casos raros ---');
H._reinicia();
T = t0;
H.reserva('c1', A, T);
comprueba('el turno que nadie usa caduca y pasa al siguiente',
    !H.reserva('c1', B, T + S).ok && (H.reserva('c1', B, T + (H.RESERVA_S + 1) * S).ok));
H._reinicia();
H.reserva('c1', A, T); H.reserva('c1', B, T);
comprueba('quien deja de pedir turno sale de la cola', H.estado('c1', T + (H.COLA_VISTO_S + 1) * S).cola.length === 1);
H._reinicia();
H.reserva('c1', A, T); H.retira(A);
comprueba('irse de la zona suelta el turno', H.estado('c1', T + S).fase === 'libre');
H._reinicia();
comprueba('aterrizar sin turno con la boca libre tambien vale', !H.aterriza('c1', A, T).guardarYa);
comprueba('una que se posara con la boca ocupada (no deberia) se guarda, no queda encima', H.aterriza('c1', B, T + S).guardarYa);
H._reinicia();
const G = nave('player_12', 'token_piloto_G');
posa(G, 'c1', T);
G.isLanded = false;
comprueba('una nave que se va volando suelta su fase', H.sueltaHuerfanas((id) => (id === G.id ? G : null)).length === 1
    && H.paraNave('c1', G, T + S).fase === '');
H._reinicia();
posa(G, 'c1', T);
comprueba('si la nave desaparece sin despedirse, lo de guardar acaba en el almacen',
    H.sueltaHuerfanas(() => null).length === 1 && H.estaGuardada(G));

console.log('--- Diez pilotos en la misma ciudad ---');
H._reinicia();
T = t0;
const diez = Array.from({ length: 10 }, (_, i) => nave('p' + i, 'token_piloto_' + i));
let t = T, solapes = 0, maxBoca = 0;
// Cada una pide turno; la primera de la cola baja y se posa en cuanto la boca la deja.
const pendientes = diez.slice();
while (pendientes.length && t < T + 600 * S) {
    for (const n of pendientes) H.reserva('c1', n, t);
    const primera = pendientes[0];
    if (H.tieneTurno('c1', primera, t) && H.puedePosarse('c1', primera, t)) {
        posa(primera, 'c1', t);
        pendientes.shift();
    }
    // Nunca dos en la boca.
    let enBoca = 0;
    for (const n of diez) { const f = H.paraNave('c1', n, t).fase; if (H.EN_BOCA.has(f)) enBoca++; }
    maxBoca = Math.max(maxBoca, enBoca);
    if (enBoca > 1) solapes++;
    tickea(t, diez);
    t += 250;
}
tickea(t + 30 * S, diez);
comprueba('las diez aterrizan y quedan guardadas', diez.every((n) => n.guardada), `en ${((t - T) / S).toFixed(0)} s`);
comprueba('nunca hay dos naves a la vez sobre la boca', solapes === 0 && maxBoca === 1);
comprueba('cada una cada ~6 s: diez en poco mas de un minuto', (t - T) / S < 75, `${((t - T) / S).toFixed(1)} s`);
const piden = diez.map((n) => H.pide('c1', n, t + 31 * S));
comprueba('las diez piden su nave a la vez y todas salen', piden.every((r) => r.ok));

fs.rmSync(TMP, { recursive: true, force: true });
console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
