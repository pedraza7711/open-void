/**
 * COMO SE VE LA APP
 *
 *     SALIDA=<carpeta> node admin/tests/foto.js [--envia]
 *
 * Abre la app en un Chrome sin ventana, monta una campaña de ejemplo a
 * traves de la propia pagina y guarda capturas en escritorio y en movil.
 * Existe por lo mismo que los bancos de fotos del cliente de Godot: una
 * pantalla hay que MIRARLA, y el administrador sigue el trabajo desde el
 * telefono.
 *
 * Con --envia, ademas manda la campaña al juego, fotografia la cola, la
 * anula y fotografia las respuestas. Usa el juego y la app que esten en
 * marcha: la app en ADMIN_URL (http://127.0.0.1:8090 por defecto).
 *
 * Habla con Chrome por el protocolo de depuracion con el `ws` del servidor,
 * para no meter un navegador automatizado entero como dependencia.
 */

const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const WebSocket = require(path.join(__dirname, '..', '..', 'server', 'node_modules', 'ws'));

const URL_APP = process.env.ADMIN_URL || 'http://127.0.0.1:8090/';
const SALIDA = process.env.SALIDA || path.join(__dirname, 'fotos');
const ENVIA = process.argv.includes('--envia');
const PUERTO_DEPURACION = 9233;
const CHROME = [
    'C:/Program Files/Google/Chrome/Application/chrome.exe',
    'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
].find((p) => fs.existsSync(p));

const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function pideJson(ruta, metodo) {
    return new Promise((resolve, reject) => {
        const req = http.request({ host: '127.0.0.1', port: PUERTO_DEPURACION, path: ruta, method: metodo || 'GET' }, (res) => {
            let t = '';
            res.on('data', (d) => { t += d; });
            res.on('end', () => { try { resolve(JSON.parse(t)); } catch (e) { reject(new Error(t)); } });
        });
        req.on('error', reject);
        req.end();
    });
}

function conecta(urlWs) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket(urlWs, { perMessageDeflate: false });
        let n = 0;
        const pendientes = new Map();
        ws.on('message', (bruto) => {
            const m = JSON.parse(bruto.toString());
            if (m.id && pendientes.has(m.id)) {
                const { ok, ko } = pendientes.get(m.id);
                pendientes.delete(m.id);
                if (m.error) ko(new Error(m.error.message)); else ok(m.result);
            }
        });
        ws.on('open', () => resolve({
            manda: (method, params) => new Promise((ok, ko) => {
                const id = ++n;
                pendientes.set(id, { ok, ko });
                ws.send(JSON.stringify({ id, method, params: params || {} }));
            }),
            cierra: () => ws.close(),
        }));
        ws.on('error', reject);
    });
}

async function evalua(cdp, expresion) {
    const r = await cdp.manda('Runtime.evaluate', { expression: expresion, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception ? r.exceptionDetails.exception.description : r.exceptionDetails.text);
    return r.result.value;
}

async function foto(cdp, nombre, ancho, movil) {
    await cdp.manda('Emulation.setDeviceMetricsOverride', { width: ancho, height: 900, deviceScaleFactor: movil ? 2 : 1, mobile: !!movil });
    await espera(600);
    const alto = await evalua(cdp, 'Math.ceil(document.documentElement.scrollHeight)');
    await cdp.manda('Emulation.setDeviceMetricsOverride', { width: ancho, height: Math.min(alto, 6000), deviceScaleFactor: movil ? 2 : 1, mobile: !!movil });
    await espera(500);
    const r = await cdp.manda('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
    const ruta = path.join(SALIDA, nombre + '.png');
    fs.writeFileSync(ruta, Buffer.from(r.data, 'base64'));
    console.log('guardada ' + ruta + ' (' + ancho + 'x' + alto + ')');
    return ruta;
}

// La campaña de ejemplo: se monta a traves de las funciones de la propia
// pagina, igual que si se hubiera rellenado el formulario.
const MONTA = `(async () => {
  const cat = estado.catalogo;
  const astillero = ciudades().find((c) => c.rol === 'astillero') || ciudades()[0];
  document.querySelector('#idea').value = 'Una banda pirata ataca el ' + astillero.nombre + ' y, mientras dura el combate, no llega Pyroxeres. Después queda chatarra flotando.';
  document.querySelector('#inicio').value = aLocal(Date.now() + 60 * 60000);
  estado.plan = {
    titulo: 'Asalto al ' + astillero.nombre,
    resumen: 'Una banda pirata ataca el astillero; la Guardia responde. Mientras dura el combate los cargueros no llegan y el Pyroxeres escasea.',
    limitaciones: ['El juego no puede dañar el astillero: el ataque se representa con la batalla y su escasez.'],
    eventos: [
      { clave: 'ataque', tipo: 'batalla', ciudadId: astillero.id, recurso: 'Pyroxeres', minutosDesdeInicio: 0, duracionMin: 0, recuperacionMin: 0,
        cuantos: 8, mena: 0, volumen: 0, impacto: 0, faccionA: 'guardia', faccionB: 'pirata', bandoA: 4,
        titulo: 'Piratas sobre el astillero', texto: 'Una banda pirata abre fuego sobre el ' + astillero.nombre + '. La Guardia de Jita sale a su encuentro y los cargueros dan media vuelta.',
        porque: 'Es el suceso de la idea. Sobre la ciudad, para que corte la ruta de los cargueros.' },
      { clave: 'escasez_pyro', tipo: 'escasez', ciudadId: astillero.id, recurso: 'Pyroxeres', minutosDesdeInicio: 15, duracionMin: 90, recuperacionMin: 0,
        cuantos: 0, mena: 0, volumen: 650, impacto: 0.9, faccionA: '', faccionB: '', bandoA: 0,
        titulo: 'Falta Pyroxeres en el astillero', texto: 'Con el combate encima de la plataforma, los cargueros no llegan: el ' + astillero.nombre + ' paga el Pyroxeres muy por encima de lo normal.',
        porque: 'Consecuencia de la batalla: con la ruta cortada, la escasez no la cubre nadie hasta que acabe el combate.' },
    ],
  };
  estado.campana = '';
  pintaPlan();
  pidePrevia();
  await new Promise((r) => setTimeout(r, 1500));
  return estado.vista ? estado.vista.filas.map((f) => f.ok ? 'ok' : f.razon) : null;
})()`;


async function main() {
    if (!CHROME) throw new Error('No hay Chrome ni Edge.');
    fs.mkdirSync(SALIDA, { recursive: true });
    const perfil = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_foto_'));
    const chrome = spawn(CHROME, ['--headless=new', '--disable-gpu', '--no-first-run', '--hide-scrollbars',
        '--remote-debugging-port=' + PUERTO_DEPURACION, '--user-data-dir=' + perfil, 'about:blank'], { stdio: 'ignore' });
    try {
        let pagina = null;
        for (let i = 0; i < 40 && !pagina; i++) {
            await espera(250);
            try {
                const lista = await pideJson('/json/list');
                pagina = lista.find((t) => t.type === 'page');
            } catch (e) { /* aun arrancando */ }
        }
        if (!pagina) throw new Error('Chrome no ha abierto.');
        const cdp = await conecta(pagina.webSocketDebuggerUrl);
        await cdp.manda('Page.enable');
        await cdp.manda('Runtime.enable');
        await cdp.manda('Emulation.setDeviceMetricsOverride', { width: 1100, height: 900, deviceScaleFactor: 1, mobile: false });
        await cdp.manda('Page.navigate', { url: URL_APP });
        await espera(2500);

        const veredictos = await evalua(cdp, MONTA);
        console.log('vista previa: ' + JSON.stringify(veredictos));
        await evalua(cdp, 'window.scrollTo(0,0)');
        await foto(cdp, 'admin_plan', 1100, false);
        await foto(cdp, 'admin_plan_movil', 390, true);

        if (ENVIA) {
            await cdp.manda('Emulation.setDeviceMetricsOverride', { width: 1100, height: 900, deviceScaleFactor: 1, mobile: false });
            // El dialogo de confirmacion no existe sin ventana: se acepta solo.
            await evalua(cdp, 'window.confirm = () => true; true');
            const enviado = await evalua(cdp, `(async () => {
              document.querySelector('#enviar').click();
              await new Promise((r) => setTimeout(r, 1000));
              return document.querySelector('#estado-envio').textContent;
            })()`);
            console.log('envio: ' + enviado);
            // Cinco segundos es lo que tarda el juego en mirar el buzon.
            await espera(8000);
            await evalua(cdp, `(async () => { await refresca(); document.querySelector('[data-vista="cola"]').click(); return true; })()`);
            await espera(800);
            const programados = await evalua(cdp, 'document.querySelectorAll("#cola-programados .item").length');
            console.log('programados en la cola: ' + programados);
            await foto(cdp, 'admin_cola', 1100, false);

            const campana = await evalua(cdp, 'document.querySelector("[data-anula-campana]") && document.querySelector("[data-anula-campana]").dataset.anulaCampana');
            if (campana) {
                await evalua(cdp, `fetch('/api/anula', {method:'POST', headers:{'Content-Type':'application/json','X-Naves-Admin':'1'}, body: JSON.stringify({campana: ${JSON.stringify(campana)}})}).then(r => r.status)`);
                await espera(8000);
                await evalua(cdp, `(async () => { await refresca(); document.querySelector('[data-vista="respuestas"]').click(); return true; })()`);
                await espera(800);
                await foto(cdp, 'admin_respuestas', 1100, false);
                const quedan = await evalua(cdp, 'document.querySelectorAll("#cola-programados .item").length');
                console.log('anulada ' + campana + '; programados que quedan: ' + quedan);
            }
        }
        cdp.cierra();
    } finally {
        chrome.kill();
        await espera(500);
        try { fs.rmSync(perfil, { recursive: true, force: true }); } catch (e) { /* Chrome aun suelta archivos */ }
    }
}

main().catch((e) => { console.log('ERROR: ' + e.message); process.exit(1); });
