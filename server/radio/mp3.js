/**
 * ============================================================
 *  DURACION DE UN MP3
 *
 *  La parrilla de la radio es una lista de "esto suena desde tal hora
 *  durante tanto": sin la duracion de cada tema no se puede programar el
 *  siguiente ni decirle a un cliente que entra tarde por donde va.
 *
 *  Se recorren las cabeceras de frame una a una, que vale igual para CBR y
 *  VBR (un VBR no se puede medir por tamaño / bitrate). Se salta la
 *  etiqueta ID3v2 del principio y se ignora la ID3v1 del final, que no
 *  parece un frame. Sin dependencias: un MP3 de cinco minutos son unos
 *  doce mil frames y se recorren en milisegundos.
 * ============================================================
 */

const fs = require('fs');

// kbps por [version MPEG1|MPEG2][capa I|II|III][indice]
const BITRATES = {
    '1-1': [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
    '1-2': [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
    '1-3': [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
    '2-1': [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
    '2-2': [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
    '2-3': [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
};
const MUESTREO = { 3: [44100, 48000, 32000], 2: [22050, 24000, 16000], 0: [11025, 12000, 8000] };


/** Lo que dice la cabecera que empieza en `i`, o null si ahi no hay frame. */
function cabecera(buf, i) {
    if (i + 4 > buf.length) return null;
    if (buf[i] !== 0xff || (buf[i + 1] & 0xe0) !== 0xe0) return null;
    const version = (buf[i + 1] >> 3) & 3;     // 3 = MPEG1, 2 = MPEG2, 0 = MPEG2.5
    const capaBits = (buf[i + 1] >> 1) & 3;    // 3 = I, 2 = II, 1 = III
    const iBitrate = buf[i + 2] >> 4;
    const iMuestreo = (buf[i + 2] >> 2) & 3;
    const relleno = (buf[i + 2] >> 1) & 1;
    if (version === 1 || capaBits === 0 || iBitrate === 0 || iBitrate === 15 || iMuestreo === 3) return null;
    const capa = 4 - capaBits;
    const v = version === 3 ? 1 : 2;
    const kbps = BITRATES[v + '-' + capa][iBitrate];
    const hz = MUESTREO[version][iMuestreo];
    let largo;
    let muestras;
    if (capa === 1) {
        largo = (Math.floor(12 * kbps * 1000 / hz) + relleno) * 4;
        muestras = 384;
    } else if (capa === 2 || v === 1) {
        largo = Math.floor(144 * kbps * 1000 / hz) + relleno;
        muestras = 1152;
    } else {
        largo = Math.floor(72 * kbps * 1000 / hz) + relleno;
        muestras = 576;
    }
    if (largo < 4) return null;
    return { largo, muestras, hz };
}


/** Duracion en milisegundos de un MP3 en memoria. 0 si no parece un MP3. */
function duracionDe(buf) {
    let i = 0;
    if (buf.length > 10 && buf.toString('latin1', 0, 3) === 'ID3') {
        const tam = ((buf[6] & 0x7f) << 21) | ((buf[7] & 0x7f) << 14) | ((buf[8] & 0x7f) << 7) | (buf[9] & 0x7f);
        i = 10 + tam + ((buf[5] & 0x10) ? 10 : 0);
    }
    let segundos = 0;
    let frames = 0;
    while (i < buf.length - 4) {
        const c = cabecera(buf, i);
        // Un frame de verdad va seguido de otro (o del final). Si no, era
        // basura que casualmente empezaba por 0xFFE y se sigue buscando.
        if (c && (i + c.largo >= buf.length - 128 || cabecera(buf, i + c.largo))) {
            segundos += c.muestras / c.hz;
            frames++;
            i += c.largo;
        } else {
            i++;
        }
    }
    return frames > 0 ? Math.round(segundos * 1000) : 0;
}


function duracionArchivo(ruta) {
    try {
        return duracionDe(fs.readFileSync(ruta));
    } catch (e) {
        return 0;
    }
}


/** Titulo y artista de la etiqueta ID3v2 (TIT2/TPE1), si la hay. */
function etiquetas(buf) {
    const out = {};
    if (buf.length < 10 || buf.toString('latin1', 0, 3) !== 'ID3') return out;
    const ver = buf[3];
    const tam = ((buf[6] & 0x7f) << 21) | ((buf[7] & 0x7f) << 14) | ((buf[8] & 0x7f) << 7) | (buf[9] & 0x7f);
    let i = 10;
    const fin = Math.min(buf.length, 10 + tam);
    while (i + 10 < fin) {
        const id = buf.toString('latin1', i, i + 4);
        if (!/^[A-Z0-9]{4}$/.test(id)) break;
        const t = ver === 4
            ? ((buf[i + 4] & 0x7f) << 21) | ((buf[i + 5] & 0x7f) << 14) | ((buf[i + 6] & 0x7f) << 7) | (buf[i + 7] & 0x7f)
            : buf.readUInt32BE(i + 4);
        if (t <= 0 || i + 10 + t > fin) break;
        if (id === 'TIT2' || id === 'TPE1') {
            const cuerpo = buf.subarray(i + 11, i + 10 + t);
            const cod = buf[i + 10];
            let texto;
            if (cod === 1 || cod === 2) {
                // UTF-16 con o sin BOM.
                let b = cuerpo;
                let le = true;
                if (b[0] === 0xff && b[1] === 0xfe) b = b.subarray(2);
                else if (b[0] === 0xfe && b[1] === 0xff) { b = b.subarray(2); le = false; }
                else if (cod === 2) le = false;
                if (!le) { b = Buffer.from(b); b.swap16 && b.length % 2 === 0 && b.swap16(); }
                texto = b.toString('utf16le');
            } else {
                texto = cuerpo.toString(cod === 3 ? 'utf8' : 'latin1');
            }
            texto = texto.replace(/\u0000/g, '').trim();
            if (texto) out[id === 'TIT2' ? 'titulo' : 'artista'] = texto;
        }
        i += 10 + t;
    }
    return out;
}


module.exports = { duracionDe, duracionArchivo, etiquetas };
