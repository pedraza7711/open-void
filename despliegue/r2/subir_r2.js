/**
 * SUBE LA BETA A CLOUDFLARE R2 y deja el manifest apuntando alli.
 *
 * Por que: los .pck pesan ~1 GB y servirlos por el tunel va contra las
 * condiciones del plan gratis de Cloudflare. R2 no cobra la salida de datos
 * (10 GB guardados gratis), asi que los jugadores bajan de R2 y el VPS solo
 * sirve el manifest, que es pequeno.
 *
 * Que hace, con server/actualizaciones/publicado/manifest.json:
 *   1. Por cada archivo del manifest, mira si ya esta en el cubo con el mismo
 *      tamano y la misma sha256 (metadato). Si no, lo sube a trozos.
 *   2. Cambia su "url" a <publico>/<archivo> y reescribe el manifest.
 *   3. Con --limpiar, borra del cubo los .pck que ya no usa el manifest.
 *      (Quien estuviera bajando la version vieja vuelve a leer el manifest
 *      al reintentar, y baja la nueva.)
 *
 * Las llaves NO van en el proyecto: se leen de C:\Users\pedra\.ssh\r2_openvoid.json
 * (o de la ruta en NAVES_R2), con este formato:
 *   { "cuenta": "<account id>", "id": "<access key id>", "secreto": "<secret>",
 *     "cubo": "openvoid-descargas", "publico": "https://descargas.openvoid.download" }
 *
 * Uso:  node despliegue\r2\subir_r2.js [--limpiar] [--probar]
 *   --probar  solo comprueba las llaves y el cubo, no sube nada.
 */
const fs = require('fs');
const path = require('path');
const os = require('os');
const { S3Client, HeadObjectCommand, ListObjectsV2Command, DeleteObjectCommand, HeadBucketCommand } = require('@aws-sdk/client-s3');
const { Upload } = require('@aws-sdk/lib-storage');

const RAIZ = path.resolve(__dirname, '..', '..');
const PUBLICADO = path.join(RAIZ, 'server', 'actualizaciones', 'publicado');
const MANIFEST = path.join(PUBLICADO, 'manifest.json');
const LLAVES = process.env.NAVES_R2 || path.join(os.homedir(), '.ssh', 'r2_openvoid.json');

const args = process.argv.slice(2);
const LIMPIAR = args.includes('--limpiar');
const PROBAR = args.includes('--probar');

function mb(n) { return (n / 1048576).toFixed(1) + ' MB'; }

async function main() {
    if (!fs.existsSync(LLAVES)) throw new Error('No encuentro las llaves de R2 en ' + LLAVES);
    const k = JSON.parse(fs.readFileSync(LLAVES, 'utf8'));
    for (const c of ['cuenta', 'id', 'secreto', 'cubo', 'publico'])
        if (!k[c]) throw new Error(`Falta "${c}" en ${LLAVES}`);
    const publico = k.publico.replace(/\/+$/, '');

    const s3 = new S3Client({
        region: 'auto',
        endpoint: `https://${k.cuenta}.r2.cloudflarestorage.com`,
        credentials: { accessKeyId: k.id, secretAccessKey: k.secreto },
    });
    await s3.send(new HeadBucketCommand({ Bucket: k.cubo }));
    console.log(`R2: cubo "${k.cubo}" accesible.`);
    if (PROBAR) return;

    const manifest = JSON.parse(fs.readFileSync(MANIFEST, 'utf8').replace(/^\uFEFF/, ''));
    for (const a of manifest.archivos) {
        const clave = path.posix.basename(String(a.url));
        const local = path.join(PUBLICADO, clave);
        let yaEsta = false;
        try {
            const h = await s3.send(new HeadObjectCommand({ Bucket: k.cubo, Key: clave }));
            yaEsta = Number(h.ContentLength) === Number(a.bytes) && (h.Metadata || {}).sha256 === a.sha256;
        } catch (e) {
            if (e.$metadata?.httpStatusCode !== 404 && e.name !== 'NotFound') throw e;
        }
        if (yaEsta) {
            console.log(`  ${clave}: ya estaba en R2 (${mb(a.bytes)})`);
        } else {
            if (!fs.existsSync(local)) throw new Error(`${clave} no esta en R2 ni en ${PUBLICADO}`);
            if (fs.statSync(local).size !== Number(a.bytes))
                throw new Error(`${clave}: el archivo local no mide lo que dice el manifest`);
            const t0 = Date.now();
            const subida = new Upload({
                client: s3,
                params: {
                    Bucket: k.cubo, Key: clave, Body: fs.createReadStream(local),
                    ContentType: 'application/octet-stream',
                    Metadata: { sha256: a.sha256 },
                },
                partSize: 32 * 1048576,
                queueSize: 4,
            });
            let ultimo = 0;
            subida.on('httpUploadProgress', (p) => {
                const ahora = Date.now();
                if (ahora - ultimo < 3000) return;
                ultimo = ahora;
                process.stdout.write(`\r  ${clave}: ${mb(p.loaded || 0)} / ${mb(a.bytes)}   `);
            });
            await subida.done();
            console.log(`\r  ${clave}: subido (${mb(a.bytes)} en ${Math.round((Date.now() - t0) / 1000)} s)        `);
        }
        a.url = `${publico}/${clave}`;
    }

    fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 4), 'utf8');
    console.log('Manifest apuntando a ' + publico);

    if (LIMPIAR) {
        const enUso = new Set(manifest.archivos.map((a) => path.posix.basename(String(a.url))));
        const lista = await s3.send(new ListObjectsV2Command({ Bucket: k.cubo }));
        for (const o of lista.Contents || []) {
            if (enUso.has(o.Key)) continue;
            await s3.send(new DeleteObjectCommand({ Bucket: k.cubo, Key: o.Key }));
            console.log(`  borrado de R2: ${o.Key} (${mb(o.Size)})`);
        }
    }
}

main().catch((e) => { console.error('ERROR: ' + (e.message || e)); process.exit(1); });
