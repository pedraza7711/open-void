"""
LOS SONIDOS DEL TOLMO (28/10/2026)

Síntesis con numpy (sin muestras de fuera): la voz es una garganta grave (diente de sierra a 45-95 Hz
con temblor, subarmónico y aspereza) pasada por formantes de una boca enorme; los golpes y pasos son
un grave que cae más ruido de gravilla. Sale a client/assets/fauna/tolmo/sonido/*.ogg (ffmpeg).

    python tools/sonidos_tolmo.py            # todos
    python tools/sonidos_tolmo.py bramido    # solo los que se nombran

Los usa client/scripts/Tolmo.gd (qué suena con cada animación y en qué segundo).
"""
import math
import os
import subprocess
import sys
import wave

import numpy as np

FS = 44100
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "client", "assets", "fauna", "tolmo", "sonido")


# ------------------------------------------------------------ piezas

def t_de(seg):
    return np.arange(int(seg * FS)) / FS


def ruido(n, semilla):
    return np.random.default_rng(semilla).uniform(-1.0, 1.0, n)


def biquad(x, b0, b1, b2, a1, a2):
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        v = b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, x[i]
        y2, y1 = y1, v
        y[i] = v
    return y


def pasabanda(x, f, q):
    w = 2 * math.pi * f / FS
    al = math.sin(w) / (2 * q)
    a0 = 1 + al
    return biquad(x, al / a0, 0.0, -al / a0, -2 * math.cos(w) / a0, (1 - al) / a0)


def pasabajos(x, f, q=0.707):
    w = 2 * math.pi * f / FS
    al = math.sin(w) / (2 * q)
    c = math.cos(w)
    a0 = 1 + al
    return biquad(x, (1 - c) / 2 / a0, (1 - c) / a0, (1 - c) / 2 / a0, -2 * c / a0, (1 - al) / a0)


def pasaaltos(x, f, q=0.707):
    w = 2 * math.pi * f / FS
    al = math.sin(w) / (2 * q)
    c = math.cos(w)
    a0 = 1 + al
    return biquad(x, (1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - al) / a0)


def curva(t, puntos):
    """Interpola [(segundo, valor)] (suave entre puntos)."""
    xs = np.array([p[0] for p in puntos])
    ys = np.array([p[1] for p in puntos])
    return np.interp(t, xs, ys)


def garganta(t, f0, semilla, aspero=0.35, sub=0.45):
    """La fuente de la voz: diente de sierra con temblor (jitter), un subarmónico (la mitad de la
    frecuencia: lo que la hace de bicho grande) y aspereza (modulación rápida)."""
    rng = np.random.default_rng(semilla)
    temblor = np.interp(t, np.linspace(0, t[-1] + 1e-3, max(8, int(t[-1] * 30))),
                        rng.normal(0, 1, max(8, int(t[-1] * 30))))
    f = f0 * (1 + 0.025 * temblor)
    fase = np.cumsum(f) / FS
    sierra = 2 * (fase % 1.0) - 1
    subarm = np.sin(2 * math.pi * fase / 2)
    rasposo = 1 + aspero * np.sin(2 * math.pi * np.cumsum(28 + 9 * temblor) / FS) * rng.uniform(0.6, 1, len(t))
    return (sierra + sub * subarm) * rasposo


def boca(x, abre, escala=0.62):
    """Formantes de una boca enorme (las de una voz, bajadas por el tamaño). `abre` 0..1: de "u" a "a"."""
    a = float(abre)
    f1 = (300 + 450 * a) * escala
    f2 = (800 + 500 * a) * escala
    f3 = 2300 * escala
    return pasabanda(x, f1, 2.2) * 1.0 + pasabanda(x, f2, 3.0) * 0.6 + pasabanda(x, f3, 4.0) * 0.25


def satura(x, k=2.0):
    return np.tanh(k * x) / np.tanh(k)


def env(t, ataque, sosten, caida):
    e = np.clip(t / max(ataque, 1e-4), 0, 1)
    e *= np.where(t > ataque + sosten, np.exp(-(t - ataque - sosten) / max(caida, 1e-4)), 1.0)
    return e


def golpe_grave(t, f_ini, f_fin, caida, semilla, polvo=0.5):
    """Un golpe pesado: un grave que cae y un estallido de ruido oscuro, con gravilla por encima."""
    f = f_fin + (f_ini - f_fin) * np.exp(-t / 0.06)
    seno = np.sin(2 * math.pi * np.cumsum(f) / FS) * np.exp(-t / caida)
    n = ruido(len(t), semilla)
    sordo = pasabajos(n, 260) * np.exp(-t / (caida * 0.5)) * 2.5
    rng = np.random.default_rng(semilla + 1)
    chas = np.zeros_like(t)
    for _ in range(int(40 * polvo)):
        i = int(rng.exponential(0.12) * FS)
        if i < len(t) - 400:
            chas[i:i + 400] += rng.uniform(0.2, 0.7) * np.exp(-np.arange(400) / 60.0) * rng.uniform(-1, 1, 400)
    grava = pasabanda(chas, 2600, 1.2) * polvo
    return seno * 1.0 + sordo + grava


# ------------------------------------------------------------ los sonidos

def voz(seg, f0, abre, vol, semilla, aspero=0.35, aire=0.25, k=2.4):
    t = t_de(seg)
    fuente = garganta(t, f0(t) if callable(f0) else f0, semilla, aspero)
    a = abre(t) if callable(abre) else np.full_like(t, abre)
    # la boca cambia: se filtra por tramos y se mezcla (barato y suficiente)
    tramos = 6
    salida = np.zeros_like(t)
    for k_t in range(tramos):
        w = np.clip(1 - np.abs(t / t[-1] * (tramos - 1) - k_t), 0, 1)
        if w.max() == 0:
            continue
        salida += boca(fuente, float(np.mean(a[w > 0]))) * w
    resuello = pasabanda(ruido(len(t), semilla + 5), 500, 0.8) * aire
    s = satura((salida + resuello) * (vol(t) if callable(vol) else vol), k)
    return s


def bramido():
    seg = 3.4
    f0 = lambda t: curva(t, [(0, 55), (0.35, 78), (1.2, 92), (2.2, 84), (3.0, 60), (3.4, 50)])
    abre = lambda t: curva(t, [(0, 0.2), (0.4, 0.9), (2.4, 1.0), (3.4, 0.4)])
    vol = lambda t: curva(t, [(0, 0), (0.25, 0.8), (0.6, 1.0), (2.4, 1.0), (3.4, 0)])
    s = voz(seg, f0, abre, vol, 11, aspero=0.55, aire=0.35, k=3.0)
    # el puñetazo al suelo del final del bramido va aparte (golpe_suelo), en su segundo
    return s


def despierta():
    seg = 2.2
    f0 = lambda t: curva(t, [(0, 40), (0.6, 52), (1.4, 60), (2.2, 45)])
    abre = lambda t: curva(t, [(0, 0.0), (1.0, 0.4), (2.2, 0.2)])
    vol = lambda t: curva(t, [(0, 0), (0.5, 0.5), (1.5, 0.7), (2.2, 0)])
    return voz(seg, f0, abre, vol, 21, aspero=0.6, aire=0.5)


def ronquido():
    """En bucle con el dormido (5 s): toma aire (ruido que sube) y lo suelta roncando."""
    seg = 5.0
    t = t_de(seg)
    ins = pasabanda(ruido(len(t), 31), 380, 0.9) * env(t, 1.6, 0.2, 0.25) * (t < 2.2) * 0.6
    fuera = voz(seg, 34.0, 0.15, lambda t: curva(t, [(0, 0), (2.1, 0), (2.5, 0.55), (4.2, 0.4), (5.0, 0)]),
                33, aspero=0.8, aire=0.6, k=1.6)
    s = ins + fuera
    return s * 0.7


def grunido():
    seg = 2.4
    f0 = lambda t: curva(t, [(0, 48), (1.0, 56), (2.4, 44)])
    vol = lambda t: curva(t, [(0, 0), (0.3, 0.6), (1.8, 0.5), (2.4, 0)])
    return voz(seg, f0, 0.25, vol, 41, aspero=0.7, aire=0.4)


def esfuerzo():
    """El gruñido de lanzar: corto, con la boca cerrándose."""
    seg = 0.9
    f0 = lambda t: curva(t, [(0, 70), (0.15, 95), (0.9, 60)])
    abre = lambda t: curva(t, [(0, 0.7), (0.9, 0.2)])
    vol = lambda t: curva(t, [(0, 0), (0.06, 1.0), (0.35, 0.8), (0.9, 0)])
    return voz(seg, f0, abre, vol, 51, aspero=0.5, aire=0.5, k=3.0)


def silbido(seg, semilla, centro=(250, 1100, 300)):
    t = t_de(seg)
    n = ruido(len(t), semilla)
    trozos = 8
    s = np.zeros_like(t)
    for k_t in range(trozos):
        w = np.clip(1 - np.abs(t / t[-1] * (trozos - 1) - k_t), 0, 1)
        f = float(np.interp(k_t / (trozos - 1), [0, 0.5, 1], centro))
        s += pasabanda(n, f, 1.4) * w
    return s * np.sin(np.pi * np.clip(t / t[-1], 0, 1)) ** 2 * 1.6


def zarpazo():
    seg = 1.2
    t = t_de(seg)
    zumba = np.zeros_like(t)
    w = silbido(0.45, 61)
    i = int(0.25 * FS)
    zumba[i:i + len(w)] = w
    gru = np.zeros_like(t)
    g = esfuerzo()
    gru[:len(g)] = g * 0.8
    return zumba + gru


def dolor():
    seg = 1.1
    f0 = lambda t: curva(t, [(0, 110), (0.12, 140), (1.1, 70)])
    abre = lambda t: curva(t, [(0, 1.0), (1.1, 0.5)])
    vol = lambda t: curva(t, [(0, 0), (0.04, 1.0), (0.4, 0.7), (1.1, 0)])
    return voz(seg, f0, abre, vol, 71, aspero=0.7, aire=0.4, k=3.2)


def muerte():
    """El quejido de morir: un rugido que se quiebra, baja y se apaga en resuello."""
    seg = 4.6
    f0 = lambda t: curva(t, [(0, 95), (0.3, 120), (1.0, 85), (2.0, 70), (3.2, 45), (4.6, 32)])
    abre = lambda t: curva(t, [(0, 1.0), (1.5, 0.8), (3.0, 0.4), (4.6, 0.1)])
    vol = lambda t: curva(t, [(0, 0), (0.08, 1.0), (1.2, 0.8), (2.5, 0.55), (3.6, 0.25), (4.6, 0)])
    return voz(seg, f0, abre, vol, 81, aspero=0.9, aire=0.6, k=2.6)


def paso(semilla):
    t = t_de(0.7)
    return golpe_grave(t, 85, 38, 0.16, semilla, polvo=0.45) * 0.8


def golpe_suelo():
    t = t_de(1.8)
    return golpe_grave(t, 110, 32, 0.45, 91, polvo=1.4)


def cae():
    """El cuerpo contra el suelo: dos golpes (el hombro y la cadera) y piedras que ruedan."""
    seg = 2.6
    t = t_de(seg)
    s = golpe_grave(t, 90, 28, 0.6, 101, polvo=1.6) * 1.2
    i = int(0.32 * FS)
    s2 = golpe_grave(t_de(seg - 0.32), 70, 30, 0.4, 102, polvo=0.8)
    s[i:] += s2 * 0.7
    return s


def piedra_rompe():
    seg = 1.4
    t = t_de(seg)
    s = golpe_grave(t, 140, 50, 0.18, 111, polvo=2.2)
    return s


def bufido():
    """El resoplido final, ya muerto: aire que sale por la nariz, sin voz."""
    seg = 1.6
    t = t_de(seg)
    return pasabanda(ruido(len(t), 121), 320, 0.7) * env(t, 0.15, 0.2, 0.5) * 1.4


SONIDOS = {
    "bramido": bramido, "despierta": despierta, "ronquido": ronquido, "grunido": grunido,
    "esfuerzo": esfuerzo, "zarpazo": zarpazo, "dolor": dolor, "muerte": muerte,
    "paso_1": lambda: paso(1), "paso_2": lambda: paso(2), "paso_3": lambda: paso(3), "paso_4": lambda: paso(4),
    "golpe_suelo": golpe_suelo, "cae": cae, "piedra_rompe": piedra_rompe, "bufido": bufido,
}


def guarda(nombre, s):
    s = pasaaltos(s, 22)                         # sin continua ni subgraves que no suenan
    s = s / max(1e-6, np.max(np.abs(s))) * 0.92
    os.makedirs(SALIDA, exist_ok=True)
    wav = os.path.join(SALIDA, nombre + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(FS)
        w.writeframes((s * 32000).astype(np.int16).tobytes())
    ogg = os.path.join(SALIDA, nombre + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)
    os.remove(wav)
    return ogg


if __name__ == "__main__":
    pedidos = sys.argv[1:] or list(SONIDOS)
    for n in pedidos:
        print("[TOLMO] sonido", guarda(n, SONIDOS[n]()))
