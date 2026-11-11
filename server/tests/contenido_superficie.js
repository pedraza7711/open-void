const assert = require('assert');
const Cities = require('../planet_cities');
const WebSocket = require('ws');

console.log('=== TEST UNITARIO: ITEM 11 ROADMAP (CONTENIDO Y YACIMIENTOS EN SUPERFICIE) ===');

let WS_URL = 'ws://localhost:8080';  // o el del servidor propio: ver _servidor.js

async function runTest() {
    // 1. Verificar generación de yacimientos y POIs
    const mockPlanet = { id: 'planet_test_1', radius: 7000, terrainSeed: 12.3, seaLevel: 0.2 };
    
    const deposits = Cities.generateDeposits(mockPlanet);
    assert(Array.isArray(deposits) && deposits.length >= 3, 'Deben generarse al menos 3 yacimientos ricos');
    console.log(`  ✅ Generados ${deposits.length} yacimientos de mineral rico.`);
    
    for (const d of deposits) {
        assert(d.richness >= 1.5, `El yacimiento ${d.name} debe tener un multiplicador de riqueza >= 1.5x`);
        assert(d.nx !== undefined && d.ny !== undefined && d.nz !== undefined, 'El yacimiento debe tener coordenadas vectoriales nx/ny/nz');
    }
    console.log(`  ✅ Verificados multiplicadores de riqueza y coordenadas vectoriales de yacimientos.`);

    const pois = Cities.generatePOIs(mockPlanet);
    assert(Array.isArray(pois) && pois.length >= 2, 'Deben generarse al menos 2 ruinas o POIs de superficie');
    console.log(`  ✅ Generados ${pois.length} POIs y ruinas en superficie.`);

    // 2. Conexión WebSocket y transmisión de planetCities estructurado
    console.log('[TEST 2] Conectando socket para verificar datos de superficie en s_init...');
    const ws = new WebSocket(WS_URL);
    await new Promise((r) => ws.on('open', r));

    let planetCitiesData = null;
    ws.on('message', (raw) => {
        const msg = JSON.parse(raw);
        if (msg.type === 's_init') {
            planetCitiesData = msg.planetCities;
        }
    });

    ws.send(JSON.stringify({
        type: 'c_auth',
        name: 'Piloto_Superficie',
        password: 'PassSurface123',
        token: 'tok_surf_test_88'
    }));

    await new Promise((r) => setTimeout(r, 800));
    assert(planetCitiesData !== null, 'El servidor debió enviar planetCities');
    
    const planetKey = Object.keys(planetCitiesData)[0];
    assert(planetKey !== undefined, 'Debe haber al menos un planeta en el sistema');

    const planetInfo = planetCitiesData[planetKey];
    assert(planetInfo.cities && planetInfo.deposits && planetInfo.pois, 'planetCities debe contener arrays de cities, deposits y pois');
    console.log(`  ✅ Recibidos correctamente los paquetes estructurados de superficie para el planeta: ${planetKey}`);

    ws.close();
    console.log('\n🎉 ¡TODAS LAS PRUEBAS DE CONTENIDO PLANETARIO EN SUPERFICIE PASARON EXITOSAMENTE!');
    process.exit(0);
}

require('./_servidor').prepara().then((u) => { WS_URL = u; return runTest(); }).catch((err) => {
    console.error('❌ PRUEBA FALLIDA:', err);
    process.exit(1);
});
