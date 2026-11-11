"""
La pista de audio del vídeo del banco de la cueva (client/tests/cueva_real.gd): las capturas no graban
sonido, así que el banco apunta qué sonó, en qué cuadro y a qué distancia (video/sonidos.json), y aquí
se mezclan los mismos .ogg del tolmo en su sitio, con la caída por distancia de Godot (unit_size) y un
eco de cueva parecido al del bus "Cueva". Sale <dir>/tolmo_cueva_sonido.mp4.

    python tools/pista_tolmo.py "_fotos_tolmo/juego"
"""
import json
import os
import subprocess
import sys
import wave

import numpy as np

FS = 44100
FPS_VIDEO = 15
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SON = os.path.join(RAIZ, "client", "assets", "fauna", "tolmo", "sonido")
UNIT = 14.0


def lee(nombre):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(SON, nombre + ".ogg"),
                          "-f", "f32le", "-ac", "1", "-ar", str(FS), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def eco(x):
    """Unos retardos con realimentación (un eco de sala grande, sin pretensiones)."""
    y = x.copy()
    for ms, g in ((53, 0.35), (89, 0.3), (131, 0.25), (197, 0.2), (281, 0.15)):
        d = int(FS * ms / 1000)
        z = np.zeros_like(x)
        z[d:] = x[:-d] * g
        y += z
    return y


def main(carpeta):
    video = os.path.join(carpeta, "video")
    son = json.load(open(os.path.join(video, "sonidos.json"), encoding="utf-8"))
    n_cuadros = len([f for f in os.listdir(video) if f.endswith(".png")])
    pista = np.zeros(int(n_cuadros / FPS_VIDEO * FS) + FS * 5)
    cache = {}
    for cuadro, nombre, db, dist, tono in son:
        if nombre not in cache:
            cache[nombre] = lee(nombre)
        s = cache[nombre]
        if abs(tono - 1.0) > 1e-3:
            s = np.interp(np.arange(0, len(s), tono), np.arange(len(s)), s)
        g = 10 ** ((db - 20 * np.log10(max(1.0, dist / UNIT))) / 20)
        i = int(cuadro / FPS_VIDEO * FS)
        f = min(len(pista), i + len(s))
        pista[i:f] += s[:f - i] * g
    pista = eco(pista)
    pista = pista / max(1e-6, np.max(np.abs(pista))) * 0.9
    wav = os.path.join(carpeta, "pista_tolmo.wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(FS)
        w.writeframes((pista * 32000).astype(np.int16).tobytes())
    salida = os.path.join(carpeta, "tolmo_cueva_sonido.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS_VIDEO), "-i",
                    os.path.join(video, "%04d.png"), "-i", wav, "-c:v", "libx264", "-pix_fmt", "yuv420p",
                    "-crf", "23", "-c:a", "aac", "-b:a", "160k", "-shortest", salida], check=True)
    os.remove(wav)
    print("pista:", len(son), "sonidos ->", salida)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(RAIZ, "_fotos_tolmo", "juego"))
