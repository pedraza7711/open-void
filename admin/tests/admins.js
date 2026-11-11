'use strict';

// Los admins del editor de mapa desde la app del mando (admin/app.js):
//
//     node admin/tests/admins.js
//
// Lista los que hay y los pilotos que existen (solo sus nombres, nada mas de la ficha); añadir y quitar
// escribe data/admins.json, que es lo que relee el servidor del juego (server/admins.js); la lista se
// limpia (sin vacios, sin repetidos aunque cambien las mayusculas); y el POST exige la cabecera.

const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');

const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_admins_'));
process.env.NAVES_DATA = DATOS;
fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify({ jugadores: {
    tok_a: { name: 'Pedro', password: 'secreta', credits: 10 },
    tok_b: { name: 'Lia', password: 'otra' },
} }));
const App = require('../app.js');
const Admins = require('../../server/admins.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function pide(puerto, metodo, ruta, cuerpo, cabecera = true) {
    return new Promise((resolve) => {
        const datos = cuerpo === undefined ? null : JSON.stringify(cuerpo);
        const headers = {};
        if (datos) {
            headers['Content-Type'] = 'application/json';
            if (cabecera) headers['X-Naves-Admin'] = '1';
        }
        const req = http.request({ host: '127.0.0.1', port: puerto, method: metodo, path: ruta, headers }, (res) => {
            let t = '';
            res.on('data', (c) => { t += c; });
            res.on('end', () => resolve({ codigo: res.statusCode, datos: t ? JSON.parse(t) : {} }));
        });
        if (datos) req.write(datos);
        req.end();
    });
}

(async () => {
    const srv = App.crea();
    await new Promise((r) => srv.listen(0, '127.0.0.1', r));
    const puerto = srv.address().port;

    let r = await pide(puerto, 'GET', '/api/admins');
    comprueba('sin archivo, ningun admin', r.codigo === 200 && r.datos.pilotos.length === 0);
    comprueba('  y los pilotos que existen, por nombre', JSON.stringify(r.datos.conocidos) === JSON.stringify(['Lia', 'Pedro']));
    comprueba('  sin nada mas de sus fichas', !JSON.stringify(r.datos).includes('secreta'));

    r = await pide(puerto, 'POST', '/api/admins', { pilotos: ['Pedro'] }, false);
    comprueba('sin la cabecera no se cambia nada', r.codigo === 403 && !fs.existsSync(path.join(DATOS, 'admins.json')));

    r = await pide(puerto, 'POST', '/api/admins', { pilotos: ['Pedro', '  pedro ', '', 'Nadie', 'x'.repeat(60)] });
    comprueba('añadir: la lista se limpia', r.codigo === 200 && JSON.stringify(r.datos.pilotos.map((p) => p.nombre)) === JSON.stringify(['Pedro', 'Nadie']),
        JSON.stringify(r.datos.pilotos));
    comprueba('  y dice cuales existen', r.datos.pilotos[0].existe === true && r.datos.pilotos[1].existe === false);
    const archivo = JSON.parse(fs.readFileSync(path.join(DATOS, 'admins.json'), 'utf8'));
    comprueba('  escrito en data/admins.json', JSON.stringify(archivo.pilotos) === JSON.stringify(['Pedro', 'Nadie']));
    await espera(1100);
    comprueba('  y el servidor del juego ya lo ve', Admins.esAdmin('PEDRO') && !Admins.esAdmin('Lia'));

    r = await pide(puerto, 'POST', '/api/admins', { pilotos: ['Nadie'] });
    await espera(1100);
    comprueba('quitar: deja de ser admin', r.codigo === 200 && !Admins.esAdmin('Pedro'));
    r = await pide(puerto, 'POST', '/api/admins', { nada: 1 });
    comprueba('una peticion sin lista no toca el archivo', r.codigo === 400
        && JSON.parse(fs.readFileSync(path.join(DATOS, 'admins.json'), 'utf8')).pilotos[0] === 'Nadie');

    srv.close();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
