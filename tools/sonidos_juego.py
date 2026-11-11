"""
SONIDOS DEL JUEGO, SINTETIZADOS (10/11/2026)

Sustituye a los sonidos y la musica que venian de ElevenLabs (plan gratuito, sin licencia comercial)
y de fuentes desconocidas: todo sale de aqui con numpy, sin muestras de fuera, como los del tolmo
(tools/sonidos_tolmo.py). Mismos nombres de archivo que antes, asi que el juego no cambia. Copia de
los anteriores en _copias/sonidos_elevenlabs_2026-11-10.

    python tools/sonidos_juego.py              # todos
    python tools/sonidos_juego.py puerta_abre  # solo los que se nombran (clave de SONIDOS)
    python tools/sonidos_juego.py --lista
    python tools/sonidos_juego.py --nuevos     # solo los que el juego esperaba y no habia

Cada sonido se deja al MISMO volumen medio que el que sustituye (lo lee de la copia), para no
descolocar la mezcla del juego. Los bucles se cierran con un fundido cruzado y no chascan.
"""
import math
import os
import subprocess
import sys
import wave

import numpy as np

FS = 48000
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(RAIZ, "client", "assets")
COPIA = os.path.join(RAIZ, "_copias", "sonidos_elevenlabs_2026-11-10")


# ------------------------------------------------------------ piezas basicas

def t_de(seg):
    return np.arange(int(seg * FS)) / FS


def rng(semilla):
    return np.random.default_rng(semilla)


def ruido(n, semilla):
    return rng(semilla).uniform(-1.0, 1.0, n)


def espectral(x, resp):
    """Filtra x multiplicando su espectro por resp(f) (f en Hz). Rapido y sin fase rara."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / FS)
    return np.fft.irfft(X * resp(f), n)


def pasabajos(x, fc, orden=2):
    return espectral(x, lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * orden)))


def pasaaltos(x, fc, orden=2):
    return espectral(x, lambda f: 1.0 / np.sqrt(1.0 + (fc / np.maximum(f, 1e-3)) ** (2 * orden)))


def pasabanda(x, fc, ancho):
    return espectral(x, lambda f: np.exp(-0.5 * ((f - fc) / ancho) ** 2))


def rosa(n, semilla):
    """Ruido rosa (1/f): viento, mar, rumor."""
    return espectral(ruido(n, semilla), lambda f: 1.0 / np.sqrt(np.maximum(f, 20.0)))


def marron(n, semilla):
    return espectral(ruido(n, semilla), lambda f: 1.0 / np.maximum(f, 15.0))


def lento(n, semilla, hz, suave=True):
    """Modulacion lenta entre 0 y 1 (rafagas, oleaje)."""
    k = max(4, int(n / FS * hz) + 4)
    puntos = rng(semilla).uniform(0, 1, k)
    x = np.linspace(0, k - 3, n)
    i = np.floor(x).astype(int)
    f = x - i
    if suave:
        f = f * f * (3 - 2 * f)
    return puntos[i] * (1 - f) + puntos[i + 1] * f


def env(t, ataque, caida, sosten=0.0):
    e = np.minimum(1.0, t / max(ataque, 1e-4))
    fin = ataque + sosten
    return np.where(t < fin, e, np.exp(-(t - fin) / max(caida, 1e-4)))


def tono(t, f, fase=0.0):
    """Senoidal de frecuencia variable (f escalar o array)."""
    f = np.broadcast_to(np.asarray(f, dtype=float), t.shape)
    return np.sin(2 * np.pi * np.cumsum(f) / FS + fase)


def sierra(t, f):
    f = np.broadcast_to(np.asarray(f, dtype=float), t.shape)
    ph = np.cumsum(f) / FS
    return 2.0 * (ph - np.floor(ph + 0.5))


def cuadrada(t, f, ancho=0.5):
    f = np.broadcast_to(np.asarray(f, dtype=float), t.shape)
    ph = np.cumsum(f) / FS
    return np.where((ph % 1.0) < ancho, 1.0, -1.0)


def satura(x, k=2.0):
    return np.tanh(x * k) / np.tanh(k)


def eco(x, retraso, fb=0.35, veces=4):
    out = x.copy()
    d = int(retraso * FS)
    g = 1.0
    for k in range(1, veces + 1):
        g *= fb
        if d * k >= len(x):
            break
        out[d * k:] += x[:len(x) - d * k] * g
    return out


def sala(x, tam=0.06, cola=0.5, semilla=3):
    """Reverberacion barata: unas cuantas reflexiones difusas."""
    out = x.copy()
    r = rng(semilla)
    for _ in range(14):
        d = int(r.uniform(0.2, 1.0) * tam * FS * 6)
        g = r.uniform(0.15, 0.35) * math.exp(-d / FS / cola)
        if d < len(x):
            out[d:] += x[:len(x) - d] * g * (1 if r.random() > 0.5 else -1)
    return out


def bucle(x, cruce=0.6):
    """Cierra un bucle: el final se funde con el principio (x debe durar cruce de mas)."""
    n = int(cruce * FS)
    cuerpo = x[:-n].copy()
    w = np.linspace(0, 1, n)
    cuerpo[:n] = cuerpo[:n] * w + x[-n:] * (1 - w)
    return cuerpo


def estereo(izq, der=None):
    return np.stack([izq, izq if der is None else der], axis=1)


def mezcla(*partes):
    n = max(len(p) for p in partes)
    out = np.zeros(n)
    for p in partes:
        out[:len(p)] += p
    return out


def pon(base, x, en):
    """Suma x dentro de base a partir del segundo en."""
    i = int(en * FS)
    if i >= len(base):
        return base
    m = min(len(x), len(base) - i)
    base[i:i + m] += x[:m]
    return base


# ------------------------------------------------------------ sonidos sueltos

def chasquido(seg=0.08, f=2400, semilla=1):
    t = t_de(seg)
    return pasabanda(ruido(len(t), semilla), f, f * 0.4) * env(t, 0.001, 0.012)


def golpe(seg=0.5, f0=90, semilla=2, metal=0.4):
    t = t_de(seg)
    cuerpo = tono(t, f0 * (1 + 0.6 * np.exp(-t * 40))) * env(t, 0.002, 0.09)
    clang = sum(tono(t, f0 * m) * env(t, 0.001, 0.05 + 0.1 * metal) * 0.2
                for m in (3.1, 5.4, 7.9)) * metal
    polvo = pasabajos(ruido(len(t), semilla), 1800) * env(t, 0.001, 0.03) * 0.6
    return cuerpo + clang + polvo


def hidraulica(seg, sube, semilla):
    """Siseo de aire y el motor de una compuerta pesada."""
    t = t_de(seg)
    u = t / seg
    f = (120 + 140 * u) if sube else (260 - 140 * u)
    motor = (sierra(t, f) * 0.25 + tono(t, f * 2) * 0.2)
    motor = pasabajos(motor, 900) * np.minimum(1, u * 8) * np.minimum(1, (1 - u) * 6)
    aire = pasabanda(ruido(len(t), semilla), 3500, 1500) * env(t, 0.03, 0.5) * 0.8
    return motor + aire


def compuerta(abre):
    seg = 2.76
    s = hidraulica(seg, abre, 11 if abre else 12) * 0.7
    if abre:
        s = pon(s, golpe(0.4, 70, 3, 0.6), 0.0)
        s = pon(s, chasquido(0.1, 1500, 4) * 0.8, 0.05)
    else:
        s = pon(s, golpe(0.6, 60, 5, 0.8) * 1.3, seg - 0.6)
    return sala(s, 0.05, 0.4)


def puerta(abre):
    """Puerta corredera neumatica de la nave."""
    seg = 1.0
    t = t_de(seg)
    u = np.clip(t / 0.55, 0, 1)
    fc = (1200 + 2600 * u) if abre else (3800 - 2600 * u)
    silbido = np.zeros(len(t))
    r = ruido(len(t), 21 if abre else 22)
    # Barrido del filtro por tramos (filtrado estatico por trozos con fundido).
    tramos = 12
    for k in range(tramos):
        a, b = k / tramos * 0.55, (k + 1) / tramos * 0.55
        m = (t >= a - 0.03) & (t < b + 0.03)
        trozo = pasabanda(r, float(np.mean(fc[m])), 900)
        w = np.clip(np.minimum(t - (a - 0.03), (b + 0.03) - t) / 0.03, 0, 1)
        silbido += trozo * w * m
    silbido *= np.sin(np.pi * np.clip(t / 0.6, 0, 1)) * 0.9
    s = silbido
    s = pon(s, golpe(0.35, 140, 23, 0.5) * 0.7, 0.55 if abre else 0.6)
    return sala(s, 0.03, 0.25)


def blaster(seg, f_ini, f_fin, semilla, cola=0.25):
    t = t_de(seg)
    caida = np.exp(-t / 0.09)
    f = f_fin + (f_ini - f_fin) * caida
    fm = tono(t, f * 1.5) * 0.6
    cuerpo = np.sin(2 * np.pi * np.cumsum(f) / FS + fm * 2.0) * env(t, 0.002, 0.12)
    zumbido = sierra(t, f * 0.5) * env(t, 0.001, 0.05) * 0.3
    chispa = pasaaltos(ruido(len(t), semilla), 4000) * env(t, 0.0005, 0.015) * 0.6
    s = satura(cuerpo + zumbido + chispa, 1.6)
    return eco(s, 0.07, 0.3, 4) * env(t, 0.0, cola * 2, cola)


def encendido(enciende):
    seg = 1.0
    t = t_de(seg)
    u = t / seg
    f = (180 + 900 * u ** 1.5) if enciende else (1080 - 900 * u ** 0.7)
    s = tono(t, f) * 0.6 + tono(t, f * 2.01) * 0.25
    e = np.minimum(1, t / 0.05) * np.minimum(1, (seg - t) / 0.25) if enciende else np.exp(-t / 0.35)
    s = s * e
    s = pon(s, chasquido(0.06, 3000, 31) * 0.5, 0.0)
    if enciende:
        s = pon(s, tono(t_de(0.2), 1320) * env(t_de(0.2), 0.005, 0.06) * 0.4, 0.75)
    return s


def barra_progreso():
    """Pitidos de interfaz que suben."""
    s = np.zeros(int(1.0 * FS))
    notas = [660, 740, 830, 880, 990, 1100, 1320]
    for i, f in enumerate(notas):
        tt = t_de(0.09)
        s = pon(s, (tono(tt, f) + 0.3 * tono(tt, f * 2)) * env(tt, 0.002, 0.03) * 0.6, i * 0.12)
    return s


def alarma_misil():
    """Aviso de misil entrante: dos tonos alternos que aprietan, y el silbido acercandose."""
    seg = 3.0
    s = np.zeros(int(seg * FS))
    t0 = 0.0
    k = 0
    while t0 < seg - 0.1:
        tt = t_de(0.11)
        f = 1450 if k % 2 == 0 else 1050
        s = pon(s, cuadrada(tt, f, 0.5) * env(tt, 0.002, 0.04, 0.05) * 0.35, t0)
        t0 += 0.22 - 0.1 * (t0 / seg)
        k += 1
    t = t_de(seg)
    silbo = pasabanda(ruido(len(t), 41), 2500, 1200) * (t / seg) ** 2 * 0.6
    return s + silbo


def fijando_misil():
    """Pitidos de fijacion que se aceleran hasta el tono continuo."""
    seg = 3.0
    s = np.zeros(int(seg * FS))
    t0, paso = 0.0, 0.35
    while t0 < 2.2:
        tt = t_de(0.07)
        s = pon(s, tono(tt, 1760) * env(tt, 0.002, 0.03, 0.03) * 0.5, t0)
        t0 += paso
        paso = max(0.07, paso * 0.82)
    tt = t_de(seg - 2.2)
    s = pon(s, tono(tt, 1760) * np.minimum(1, (seg - 2.2 - tt) / 0.1) * 0.45, 2.2)
    return s


# ------------------------------------------------------------ bucles

def viento(seg, semilla, fuerza=1.0, agudo=900):
    n = int(seg * FS)
    base = rosa(n, semilla)
    rafa = lento(n, semilla + 1, 0.4)
    lejos = pasabajos(base, agudo * 0.5)
    cerca = pasabanda(base, agudo, agudo * 0.6)
    silbo = pasabanda(ruido(n, semilla + 2), agudo * 2.2, 120) * 0.15 * rafa ** 2
    return (lejos * (0.6 + 0.4 * rafa) + cerca * rafa * fuerza + silbo) * 0.8


def mar(seg, semilla):
    n = int(seg * FS)
    t = np.arange(n) / FS
    ola = (0.5 + 0.5 * np.sin(2 * np.pi * t / 3.7)) ** 2
    ola2 = (0.5 + 0.5 * np.sin(2 * np.pi * t / 5.3 + 1.3)) ** 3
    grave = pasabajos(marron(n, semilla), 400)
    espuma = pasabanda(ruido(n, semilla + 1), 2500, 2000) * (ola * 0.5 + ola2 * 0.6)
    return grave * (0.5 + 0.5 * ola) + espuma * 0.5


def motor(seg, semilla, tipo):
    n = int(seg * FS)
    t = np.arange(n) / FS
    rugido = pasabajos(marron(n, semilla), 260 if tipo == "espacio" else 700)
    temblor = 0.85 + 0.15 * lento(n, semilla + 1, 6)
    if tipo == "atmosfera":
        chorro = pasabanda(rosa(n, semilla + 2), 1400, 1000) * 0.6
        tonal = (sierra(t, 55) * 0.2 + tono(t, 110) * 0.15)
        return (rugido + chorro + pasabajos(tonal, 600)) * temblor
    if tipo == "espacio":
        # En el vacio lo que se oye es el casco: un zumbido grave y su vibracion.
        zumbido = tono(t, 48) * 0.5 + tono(t, 96.4) * 0.25 + tono(t, 144.7) * 0.1
        return (rugido * 0.8 + zumbido * (0.8 + 0.2 * lento(n, semilla + 3, 0.5))) * temblor
    # oceano: empuje bajo el agua, burbujeo
    burbujas = np.zeros(n)
    r = rng(semilla + 4)
    for _ in range(int(seg * 40)):
        d = r.uniform(0.02, 0.06)
        tt = t_de(d)
        f = r.uniform(300, 1200)
        b = tono(tt, f * (1 + 2 * tt / d)) * env(tt, 0.002, d / 3) * r.uniform(0.1, 0.3)
        pon(burbujas, b, r.uniform(0, seg - d))
    return (pasabajos(rugido, 400) + burbujas) * temblor


def pasillo_estacion(seg, semilla):
    n = int(seg * FS)
    t = np.arange(n) / FS
    zumbido = tono(t, 50) * 0.35 + tono(t, 100) * 0.2 + tono(t, 150) * 0.08
    aire = pasabajos(rosa(n, semilla), 700) * 0.6
    s = zumbido + aire
    r = rng(semilla + 1)
    for _ in range(3):
        tt = t_de(0.15)
        pon(s, tono(tt, r.choice([880, 1175, 1320])) * env(tt, 0.003, 0.05) * 0.08, r.uniform(0.5, seg - 1))
    return s


# ------------------------------------------------------------ ambientes de bioma

def pajaro(semilla, f=3200, notas=4):
    r = rng(semilla)
    s = np.zeros(int(1.2 * FS))
    t0 = 0.0
    for _ in range(notas):
        d = r.uniform(0.05, 0.14)
        tt = t_de(d)
        fi = f * r.uniform(0.85, 1.2)
        barrido = fi * (1 + r.uniform(-0.3, 0.4) * tt / d)
        trino = 1 + 0.05 * np.sin(2 * np.pi * r.uniform(30, 60) * tt)
        pon(s, tono(tt, barrido * trino) * np.sin(np.pi * tt / d) ** 2, t0)
        t0 += d + r.uniform(0.02, 0.1)
    return s


def grillos(seg, semilla, f=4600, densidad=1.0):
    n = int(seg * FS)
    t = np.arange(n) / FS
    out = np.zeros(n)
    r = rng(semilla)
    for k in range(int(3 * densidad) + 1):
        fk = f * r.uniform(0.9, 1.1)
        ritmo = r.uniform(14, 22)
        pulso = (np.sin(2 * np.pi * ritmo * t + r.uniform(0, 6)) > 0.3).astype(float)
        frase = (np.sin(2 * np.pi * r.uniform(0.3, 0.7) * t + r.uniform(0, 6)) > -0.2).astype(float)
        out += tono(t, fk) * pulso * frase * r.uniform(0.15, 0.3)
    return pasabajos(out, 7000)


def ranas(seg, semilla, cuantas=10):
    s = np.zeros(int(seg * FS))
    r = rng(semilla)
    for _ in range(cuantas):
        f = r.uniform(140, 420)
        tt = t_de(r.uniform(0.12, 0.25))
        croar = sierra(tt, f * (1 + 0.15 * np.sin(2 * np.pi * 28 * tt)))
        croar = pasabanda(croar, f * 3, f * 1.5) * np.sin(np.pi * tt / tt[-1]) * r.uniform(0.3, 0.6)
        for rep in range(r.integers(1, 4)):
            pon(s, croar, r.uniform(0, seg - 0.4) if rep == 0 else 0)
    return s


def gotas(seg, semilla, cuantas=12):
    s = np.zeros(int(seg * FS))
    r = rng(semilla)
    for _ in range(cuantas):
        tt = t_de(0.08)
        f = r.uniform(900, 2200)
        pon(s, tono(tt, f * (1 + 1.5 * tt / 0.08)) * env(tt, 0.001, 0.02) * r.uniform(0.2, 0.5), r.uniform(0, seg - 0.1))
    return s


def zumbido_insecto(seg, semilla):
    n = int(seg * FS)
    t = np.arange(n) / FS
    f = 220 + 30 * np.sin(2 * np.pi * 0.7 * t)
    return pasabajos(sierra(t, f), 1500) * lento(n, semilla, 0.6) ** 3 * 0.15


def brillo(seg, semilla, base=880, cuantas=8):
    """Campanillas lejanas y frias (aurora, setas)."""
    s = np.zeros(int(seg * FS))
    r = rng(semilla)
    escala = [1, 9 / 8, 6 / 5, 3 / 2, 8 / 5, 2]
    for _ in range(cuantas):
        tt = t_de(1.5)
        f = base * r.choice(escala) * r.choice([1, 2])
        nota = (tono(tt, f) + 0.3 * tono(tt, f * 2.76)) * env(tt, 0.01, 0.45) * r.uniform(0.08, 0.18)
        pon(s, nota, r.uniform(0, seg - 1.5))
    return sala(s, 0.1, 1.2)


def colchon(seg, semilla, f=110):
    """Fondo tonal suave e inquietante (setas, aurora)."""
    n = int(seg * FS)
    t = np.arange(n) / FS
    s = sum(tono(t, f * m * (1 + 0.002 * k)) * a for k, (m, a) in enumerate(((1, 0.3), (1.5, 0.2), (2.01, 0.12), (3, 0.06))))
    return s * (0.6 + 0.4 * lento(n, semilla, 0.2))


def ambiente(nombre):
    seg = 8.6   # 8 s de bucle + 0,6 de fundido
    sem = sum(ord(c) * (i + 1) for i, c in enumerate(nombre))
    n = int(seg * FS)
    partes = []
    if nombre == "amb_bosque_dia":
        partes = [viento(seg, sem, 0.6, 1800) * 0.6]
        for k in range(5):
            partes.append(np.pad(pajaro(sem + k, 2800 + 600 * k, 3 + k % 3), (int((0.5 + 1.5 * k) * FS), 0))[:n] * 0.35)
    elif nombre == "amb_bosque_noche":
        partes = [viento(seg, sem, 0.3, 1200) * 0.4, grillos(seg, sem, 4400, 1.0)]
    elif nombre == "amb_desierto_dia":
        partes = [viento(seg, sem, 1.0, 1100)]
    elif nombre == "amb_desierto_noche":
        partes = [viento(seg, sem, 0.5, 700) * 0.6, grillos(seg, sem, 5200, 0.4) * 0.6]
    elif nombre == "amb_pradera_dia":
        partes = [viento(seg, sem, 0.5, 1500) * 0.5, zumbido_insecto(seg, sem)]
        for k in range(3):
            partes.append(np.pad(pajaro(sem + k, 3600 + 400 * k, 5), (int((1 + 2.4 * k) * FS), 0))[:n] * 0.3)
    elif nombre == "amb_pradera_noche":
        partes = [viento(seg, sem, 0.3, 1000) * 0.3, grillos(seg, sem, 4800, 1.6)]
    elif nombre == "amb_sabana_dia":
        partes = [viento(seg, sem, 0.8, 900) * 0.7, grillos(seg, sem, 6200, 0.6) * 0.4]
        partes.append(np.pad(pajaro(sem, 1900, 3), (int(3.0 * FS), 0))[:n] * 0.3)
    elif nombre == "amb_sabana_noche":
        partes = [viento(seg, sem, 0.3, 700) * 0.4, grillos(seg, sem, 4200, 1.2), ranas(seg, sem, 4) * 0.4]
    elif nombre == "amb_pantano_dia":
        partes = [pasabajos(rosa(n, sem), 500) * 0.4, ranas(seg, sem, 6), gotas(seg, sem, 10), zumbido_insecto(seg, sem + 1)]
    elif nombre == "amb_pantano_noche":
        partes = [pasabajos(rosa(n, sem), 400) * 0.3, ranas(seg, sem, 18), grillos(seg, sem, 3800, 0.8) * 0.6]
    elif nombre == "amb_setas_dia":
        partes = [colchon(seg, sem, 98) * 0.5, gotas(seg, sem, 8) * 0.6, brillo(seg, sem, 660, 5)]
    elif nombre == "amb_setas_noche":
        partes = [colchon(seg, sem, 82) * 0.6, brillo(seg, sem, 520, 9)]
    elif nombre == "amb_aurora_dia":
        partes = [viento(seg, sem, 0.9, 1600) * 0.8, brillo(seg, sem, 1046, 5) * 0.7]
    elif nombre == "amb_aurora_noche":
        partes = [viento(seg, sem, 0.5, 1400) * 0.5, colchon(seg, sem, 131) * 0.3, brillo(seg, sem, 784, 10)]
    elif nombre == "amb_montana":
        partes = [viento(seg, sem, 1.4, 1300) * 1.1]
    izq = bucle(mezcla(*partes)[:n])
    # El derecho, el mismo ambiente con otra semilla de viento: da anchura sin sonar a eco.
    der = np.roll(izq, int(0.37 * FS))
    return estereo(izq, der)


# ------------------------------------------------------------ musica

def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def musica_retro(seg=170.0):
    """Synthwave espacial a 96 ppm: colchon, arpegio, bajo y bateria de caja de ritmos.
    Am - F - C - G, con un puente en Dm - Em y vuelta."""
    bpm = 96.0
    negra = 60.0 / bpm
    compas = negra * 4
    n = int(seg * FS)
    L = np.zeros(n)
    R = np.zeros(n)
    acordes = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]          # Am F C G
    puente = [[50, 53, 57], [52, 55, 59], [53, 57, 60], [52, 56, 59]]           # Dm Em F E
    forma = ["intro", "a", "a", "b", "a", "puente", "a", "b", "fin"]
    secciones = {"intro": 4, "a": 8, "b": 8, "puente": 8, "fin": 4}
    t_ac = 0.0
    r = rng(808)

    def nota_pad(f, d):
        tt = t_de(d)
        s = sum(sierra(tt, f * (1 + det)) for det in (-0.004, 0.0, 0.005)) / 3
        return pasabajos(s, 1400) * env(tt, 0.4, 0.8, d - 1.2)

    def nota_arp(f, d):
        tt = t_de(d)
        s = cuadrada(tt, f, 0.3) * 0.5 + tono(tt, f * 2) * 0.2
        return pasabajos(s, 3000) * env(tt, 0.003, 0.12)

    def bombo():
        tt = t_de(0.35)
        return tono(tt, 50 + 90 * np.exp(-tt * 30)) * env(tt, 0.001, 0.12)

    def caja():
        tt = t_de(0.3)
        return (pasabanda(ruido(len(tt), int(r.integers(1, 9999))), 2000, 1500) * env(tt, 0.001, 0.07)
                + tono(tt, 190) * env(tt, 0.001, 0.05) * 0.5)

    def charles():
        tt = t_de(0.06)
        return pasaaltos(ruido(len(tt), int(r.integers(1, 9999))), 7000) * env(tt, 0.001, 0.015)

    pad_b = bombo()
    for sec in forma:
        for c in range(secciones[sec]):
            if t_ac + compas > seg:
                break
            ac = (puente if sec == "puente" else acordes)[c % 4]
            i0 = int(t_ac * FS)
            # colchon
            for m in ac:
                p = nota_pad(midi_hz(m), compas + 0.6) * 0.16
                pon(L, p, t_ac)
                pon(R, np.roll(p, 200), t_ac)
            # bajo en corcheas
            if sec not in ("intro",):
                for k in range(8):
                    tt = t_de(negra / 2)
                    b = (sierra(tt, midi_hz(ac[0] - 12)) * 0.6 + tono(tt, midi_hz(ac[0] - 24)) * 0.5)
                    b = pasabajos(b, 500) * env(tt, 0.004, 0.18)
                    pon(L, b * 0.32, t_ac + k * negra / 2)
                    pon(R, b * 0.32, t_ac + k * negra / 2)
            # arpegio en semicorcheas
            if sec in ("a", "puente", "fin") or (sec == "b" and c % 2 == 0):
                patron = [0, 1, 2, 1, 2, 0, 1, 2]
                for k in range(16):
                    m = ac[patron[k % 8]] + (12 if k % 8 >= 5 else 0) + 12
                    a = nota_arp(midi_hz(m), negra / 4 + 0.1) * 0.11
                    lado = 0.3 * math.sin(k * 0.7)
                    pon(L, a * (1 - lado), t_ac + k * negra / 4)
                    pon(R, a * (1 + lado), t_ac + k * negra / 4)
            # bateria
            if sec in ("a", "b", "puente"):
                for k in range(4):
                    pon(L, pad_b * 0.5, t_ac + k * negra)
                    pon(R, pad_b * 0.5, t_ac + k * negra)
                    if k % 2 == 1:
                        cj = caja() * 0.28
                        pon(L, cj, t_ac + k * negra)
                        pon(R, cj, t_ac + k * negra)
                    for h in range(2):
                        ch = charles() * 0.12
                        pon(L, ch * 0.7, t_ac + k * negra + h * negra / 2)
                        pon(R, ch, t_ac + k * negra + h * negra / 2)
            # melodia en la seccion b
            if sec == "b":
                frase = [76, 74, 72, 71] if c % 2 == 0 else [72, 71, 69, 67]
                for k, m in enumerate(frase):
                    tt = t_de(negra * 0.95)
                    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * tt) * np.minimum(1, tt / 0.3)
                    mel = (sierra(tt, midi_hz(m) * vib) * 0.4 + tono(tt, midi_hz(m) * vib) * 0.4)
                    mel = pasabajos(mel, 2600) * env(tt, 0.02, 0.3, negra * 0.5) * 0.17
                    pon(L, mel, t_ac + k * negra)
                    pon(R, mel, t_ac + k * negra + 0.012)
            t_ac += compas
    # eco de cinta y sala
    L = eco(L, negra * 0.75, 0.25, 3)
    R = eco(R, negra * 0.75 + 0.01, 0.25, 3)
    fade = np.minimum(1, np.minimum(np.arange(n) / FS / 2.0, (seg - np.arange(n) / FS) / 5.0))
    return estereo(satura(L * fade, 1.2), satura(R * fade, 1.2))


# ------------------------------------------------------------ catalogo

def mono(f):
    return lambda: estereo(f())


S = "sonido"
SONIDOS = {
    "compuerta_abre": (S + "/airlock_gate_open_#2-1790463114828.mp3", mono(lambda: compuerta(True))),
    "compuerta_cierra": (S + "/airlock_gate_close_#4-1790463222288.mp3", mono(lambda: compuerta(False))),
    "pasillo": (S + "/ambient_sci-fi_corri_.mp3", mono(lambda: bucle(pasillo_estacion(6.4, 51)))),
    "puerta_abre": (S + "/door open.mp3", mono(lambda: puerta(True))),
    "puerta_cierra": (S + "/close door.mp3", mono(lambda: puerta(False))),
    "blaster": (S + "/disparo_blaster.mp3", mono(lambda: blaster(1.2, 2400, 300, 61))),
    "blaster_corto": (S + "/laser_blaster_corto.mp3", mono(lambda: blaster(0.36, 2800, 500, 62, 0.08))),
    "blaster_largo": (S + "/laser_blaster_single.mp3", mono(lambda: blaster(2.0, 1900, 180, 63, 0.5))),
    "pistola": (S + "/pistol_blaster_shot_#2-1790562440682.mp3", mono(lambda: blaster(1.2, 3200, 600, 64))),
    "apaga": (S + "/off.mp3", mono(lambda: encendido(False))),
    "enciende": (S + "/on.mp3", mono(lambda: encendido(True))),
    "progreso": (S + "/progress_bar.mp3", mono(barra_progreso)),
    "misil_entrante": (S + "/scify_misile_incomin.mp3", mono(alarma_misil)),
    "misil_fijando": (S + "/tracking_missile.mp3", mono(fijando_misil)),
    "viento_vuelo": (S + "/ambiente_atmosfera_bucle.ogg", mono(lambda: bucle(viento(8.0, 71, 1.0, 1000)))),
    "mar_vuelo": (S + "/ambiente_oceano_bucle.ogg", mono(lambda: bucle(mar(8.0, 72)))),
    "motor_atmosfera": (S + "/thruster_atmosfera_bucle.ogg", mono(lambda: bucle(motor(8.0, 73, "atmosfera")))),
    "motor_espacio": (S + "/thruster_espacio_bucle.ogg", mono(lambda: bucle(motor(9.8, 74, "espacio")))),
    "motor_oceano": (S + "/thruster_oceano_bucle.ogg", mono(lambda: bucle(motor(8.0, 75, "oceano")))),
    # Los de musica/ de 8 s eran las mismas tomas sin recortar (los usan bancos del servidor).
    "m_atmosfera": ("musica/atmosfera.mp3", mono(lambda: viento(8.0, 81, 1.0, 1000))),
    "m_mar": ("musica/ocean_open_water._lo_#3-1790299124619.mp3", mono(lambda: mar(8.0, 82))),
    "m_motor_atmosfera": ("musica/thruster_atmosfera.mp3", mono(lambda: motor(8.0, 83, "atmosfera"))),
    "m_motor_espacio": ("musica/thruster_espacio.mp3", mono(lambda: motor(8.0, 84, "espacio"))),
    "m_motor_oceano": ("musica/trhuster_ocean.mp3", mono(lambda: motor(8.0, 85, "oceano"))),
    "musica": ("musica/espacio_retro_80.mp3", musica_retro),
}
for _b in ["aurora_dia", "aurora_noche", "bosque_dia", "bosque_noche", "desierto_dia", "desierto_noche",
           "montana", "pantano_dia", "pantano_noche", "pradera_dia", "pradera_noche", "sabana_dia",
           "sabana_noche", "setas_dia", "setas_noche"]:
    SONIDOS["amb_" + _b] = (S + "/biomas/amb_%s.ogg" % _b, (lambda nb: lambda: ambiente(nb))("amb_" + _b))


# ------------------------------------------------------------ los que el juego esperaba y no habia
# (SonidoAmbiente.gd: lechos, puntuales con variantes _1.._n, pasos, caidas y posados por suelo).
# No sustituyen a nada, asi que se nivelan por el PICO (dB) en vez de por el volumen de un original.

def rafaga(semilla):
    seg = 2.6
    t = t_de(seg)
    forma = np.sin(np.pi * t / seg) ** 1.5
    return viento(seg, semilla, 1.6, 1200) * forma


def ave_sabana(semilla):
    r = rng(semilla)
    s = np.zeros(int(1.6 * FS))
    t0 = 0.0
    for _ in range(int(r.integers(3, 6))):
        d = r.uniform(0.12, 0.2)
        tt = t_de(d)
        f = r.uniform(900, 1400) * (1 - 0.25 * tt / d)
        nota = (tono(tt, f) + 0.5 * tono(tt, f * 2) + 0.25 * sierra(tt, f)) * np.sin(np.pi * tt / d)
        pon(s, nota, t0)
        t0 += d + r.uniform(0.05, 0.12)
    return sala(s, 0.08, 0.6)


def rana(semilla):
    return ranas(1.2, semilla, 1)


def chapoteo(semilla, fuerza=1.0):
    seg = 0.7
    t = t_de(seg)
    r = rng(semilla)
    golpe_agua = pasabanda(ruido(len(t), semilla), 1500, 1200) * env(t, 0.004, 0.09) * fuerza
    s = golpe_agua + gotas(seg, semilla + 1, int(6 * fuerza) + 2) * 0.6
    return pasabajos(s, 6000)


def burbuja(semilla):
    r = rng(semilla)
    s = np.zeros(int(0.8 * FS))
    for k in range(int(r.integers(1, 4))):
        d = r.uniform(0.05, 0.12)
        tt = t_de(d)
        f = r.uniform(250, 700)
        pon(s, tono(tt, f * (1 + 2.5 * tt / d)) * env(tt, 0.002, d / 2.5), k * r.uniform(0.08, 0.2))
    return s


def pajaro_canto(semilla):
    r = rng(semilla)
    s = np.zeros(int(2.2 * FS))
    t0 = 0.0
    base = r.uniform(2600, 3800)
    for frase in range(2):
        trozo = pajaro(semilla * 7 + frase, base * r.uniform(0.9, 1.1), int(r.integers(4, 8)))
        pon(s, trozo, t0)
        t0 += 0.9
    return sala(s, 0.06, 0.5)


def abeja_pasa(semilla):
    seg = 2.2
    t = t_de(seg)
    r = rng(semilla)
    u = t / seg
    doppler = 1 + 0.08 * (0.5 - u)
    f = r.uniform(190, 240) * doppler * (1 + 0.02 * np.sin(2 * np.pi * 9 * t))
    zumb = pasabajos(sierra(t, f), 2500) + 0.3 * pasabanda(ruido(len(t), semilla), 800, 300)
    return zumb * np.exp(-((u - 0.5) / 0.22) ** 2)


def esporas_puf(semilla):
    seg = 0.9
    t = t_de(seg)
    puf = pasabajos(ruido(len(t), semilla), 900) * env(t, 0.01, 0.12)
    chispas = pasaaltos(ruido(len(t), semilla + 1), 6000) * env(t, 0.02, 0.3) * 0.25
    return puf + chispas + brillo(seg + 1.6, semilla, 1200, 1)[:len(t)] * 0.8


def crujido(seg, semilla, f0, ritmo, res):
    """Chirrido de fibra o madera: tren de pulsos de ritmo variable por un resonador."""
    r = rng(semilla)
    n = int(seg * FS)
    s = np.zeros(n)
    t0 = 0.0
    while t0 < seg:
        i = int(t0 * FS)
        if i < n:
            s[i] = r.uniform(0.6, 1.0)
        t0 += 1.0 / (ritmo * r.uniform(0.6, 1.4) * (1 + 0.8 * math.sin(math.pi * t0 / seg)))
    return pasabanda(s, f0, res) * np.sin(np.pi * np.arange(n) / n)


def seta_cruje(semilla):
    return crujido(0.9, semilla, 420, 55, 140)


def hielo_cruje(semilla):
    """Grieta en el hielo: chasquido seco y el 'piu' dispersivo de la placa."""
    seg = 1.4
    t = t_de(seg)
    r = rng(semilla)
    s = chasquido(0.05, 3500, semilla) * 1.2
    s = mezcla(s, np.zeros(len(t)))
    for k in range(3):
        d = r.uniform(0.25, 0.5)
        tt = t_de(d)
        f = 300 + r.uniform(2500, 4500) * np.exp(-tt / (d / 4))
        pon(s, tono(tt, f) * env(tt, 0.001, d / 3) * 0.4, k * r.uniform(0.03, 0.12))
    return sala(s, 0.12, 0.9)


def roce_hierba():
    seg = 4.6
    n = int(seg * FS)
    roce = pasabanda(ruido(n, 901), 3500, 1800) * (0.4 + 0.6 * lento(n, 902, 3))
    return bucle(roce)


def latido():
    seg = 1.0  # 60 ppm: el juego le sube el pitch con el estres
    s = np.zeros(int(seg * FS))
    for en, f, v in ((0.0, 55, 1.0), (0.22, 48, 0.7)):
        tt = t_de(0.25)
        pon(s, pasabajos(tono(tt, f * (1 + 0.5 * np.exp(-tt * 30))) * env(tt, 0.004, 0.06), 200) * v, en)
    return s


def respiracion_g():
    seg = 2.4
    t = t_de(seg)
    n = len(t)
    fase = (t % seg) / seg
    entra = np.where(fase < 0.45, np.sin(np.pi * fase / 0.45), 0.0)
    sale = np.where(fase >= 0.5, np.sin(np.pi * (fase - 0.5) / 0.5), 0.0)
    aire = ruido(n, 911)
    s = pasabanda(aire, 1100, 500) * entra ** 1.5 + pasabanda(aire, 700, 400) * sale ** 1.2 * 0.8
    gru = pasabajos(sierra(t, 95), 500) * sale ** 3 * 0.25   # el esfuerzo contra la G
    return s + gru


def amb_costa():
    seg = 8.6
    n = int(seg * FS)
    t = np.arange(n) / FS
    rompe = np.zeros(n)
    for en in (0.4, 3.3, 6.1):
        tt = t_de(2.4)
        ola = pasabanda(rosa(len(tt), int(en * 100)), 1800, 1500) * env(tt, 0.25, 0.9)
        pon(rompe, ola, en)
    s = mar(seg, 921) * 0.6 + rompe + viento(seg, 922, 0.4, 900) * 0.3
    izq = bucle(s)
    return estereo(izq, np.roll(izq, int(0.31 * FS)))


# Pasos: [color del ruido (Hz), ancho, cuerpo grave (Hz), duracion, crujidos, extra]
SUELO_PASO = {
    "hierba": (2800, 1800, 110, 0.18, 14, None),
    "hierba_seca": (4200, 2200, 120, 0.2, 30, None),
    "barro": (900, 500, 140, 0.28, 0, "barro"),
    "agua": (1600, 1300, 120, 0.3, 0, "agua"),
    "nieve": (2200, 1500, 90, 0.26, 45, None),
    "musgo": (700, 400, 100, 0.2, 0, None),
    "roca": (1800, 900, 160, 0.12, 4, "roca"),
    "arena": (4500, 2500, 80, 0.22, 8, None),
    "metal": (2500, 800, 180, 0.3, 0, "metal"),
}


def paso(suelo, semilla, fuerza=1.0):
    fc, ancho, grave, d, crujidos, extra = SUELO_PASO[suelo]
    d *= 1 + 0.4 * (fuerza - 1)
    t = t_de(d + 0.25)
    r = rng(semilla)
    textura = pasabanda(ruido(len(t), semilla), fc * r.uniform(0.9, 1.1), ancho) * env(t, 0.006, d / 3)
    s = textura + tono(t, grave * (1 + 0.6 * np.exp(-t * 50))) * env(t, 0.002, 0.04) * 0.6 * fuerza
    for _ in range(crujidos):
        pon(s, chasquido(0.02, fc * r.uniform(0.8, 1.4), int(r.integers(1, 99999))) * r.uniform(0.1, 0.4),
            r.uniform(0, d * 0.8))
    if extra == "barro":
        tt = t_de(0.2)
        pon(s, pasabajos(tono(tt, 320 * (1 - 0.5 * tt / 0.2)) * env(tt, 0.01, 0.06), 900) * 0.5, d * 0.5)
    elif extra == "agua":
        s = mezcla(s, chapoteo(semilla, 0.6 * fuerza))
    elif extra == "roca":
        s = pon(s, chasquido(0.04, 2600, semilla + 5) * 0.8, 0.0)
    elif extra == "metal":
        s = mezcla(s, golpe(0.5, 210, semilla, 1.0) * 0.6)
    return s * fuerza


def posado(suelo, semilla):
    """El tren de la nave apoyando: golpe grave, amortiguador y el suelo que cruje bajo los patines."""
    seg = 1.6
    s = golpe(1.0, 45, semilla, 0.7) * 1.4
    s = mezcla(s, np.zeros(int(seg * FS)))
    s = pon(s, hidraulica(0.8, False, semilla) * 0.35, 0.05)
    for k in range(3):
        s = pon(s, paso(suelo, semilla + k, 1.6) * 0.7, 0.02 + k * 0.05)
    return sala(s, 0.05, 0.5)


NUEVOS = {}
B = S + "/biomas/"
for _n, _f, _p in (("viento_suave", lambda: bucle(viento(8.6, 931, 0.5, 900)), -16),
                   ("viento_fuerte", lambda: bucle(viento(8.6, 932, 1.6, 1300)), -8),
                   ("ventisca", lambda: bucle(viento(8.6, 933, 2.0, 1900) + pasaaltos(rosa(int(8.6 * FS), 934), 3000) * 0.4), -8),
                   ("roce_hierba", roce_hierba, -14), ("latido", latido, -6), ("respiracion_g", respiracion_g, -8)):
    NUEVOS[_n] = (B + _n + ".ogg", mono(_f), _p)
NUEVOS["amb_costa"] = (B + "amb_costa.ogg", amb_costa, -14)
for _n, _f, _v in (("ave_sabana", ave_sabana, 3), ("rafaga", rafaga, 3), ("rana", rana, 4), ("chapoteo", chapoteo, 3),
                   ("burbuja", burbuja, 3), ("pajaro_canto", pajaro_canto, 4), ("abeja_pasa", abeja_pasa, 2),
                   ("esporas_puf", esporas_puf, 3), ("seta_cruje", seta_cruje, 3), ("hielo_cruje", hielo_cruje, 4)):
    for _i in range(1, _v + 1):
        NUEVOS["%s_%d" % (_n, _i)] = (B + "%s_%d.ogg" % (_n, _i),
                                      (lambda f, s: mono(lambda: f(s)))(_f, 1000 + 17 * _i + len(_n)), -6)
for _s in SUELO_PASO:
    for _i in range(1, 5):
        NUEVOS["paso_%s_%d" % (_s, _i)] = (B + "paso_%s_%d.ogg" % (_s, _i),
                                           (lambda su, se: mono(lambda: paso(su, se)))(_s, 2000 + 31 * _i), -6)
    for _i in range(1, 3):
        NUEVOS["caida_%s_%d" % (_s, _i)] = (B + "caida_%s_%d.ogg" % (_s, _i),
                                            (lambda su, se: mono(lambda: paso(su, se, 1.8)))(_s, 3000 + 31 * _i), -3)
        NUEVOS["posado_%s_%d" % (_s, _i)] = (B + "posado_%s_%d.ogg" % (_s, _i),
                                             (lambda su, se: mono(lambda: posado(su, se)))(_s, 4000 + 31 * _i), -3)


def volumen_medio(ruta):
    """mean_volume (dB) que da ffmpeg; None si no se puede leer."""
    if not os.path.exists(ruta):
        return None
    r = subprocess.run(["ffmpeg", "-i", ruta, "-af", "volumedetect", "-f", "null", "-"],
                       capture_output=True, text=True)
    for linea in r.stderr.splitlines():
        if "mean_volume:" in linea:
            return float(linea.split("mean_volume:")[1].split("dB")[0])
    return None


def guarda(rel, s, pico_db=None):
    s = np.asarray(s, dtype=float)
    s = s - s.mean(axis=0)
    if pico_db is not None:
        objetivo = pico_db
        s = s * (10 ** (pico_db / 20) / (float(np.max(np.abs(s))) + 1e-9))
    else:
        rms = math.sqrt(float(np.mean(s ** 2))) + 1e-9
        objetivo = volumen_medio(os.path.join(COPIA, rel.split("/", 1)[1] if rel.startswith("sonido/") else rel))
        if objetivo is None:
            objetivo = -16.0
        s = s * (10 ** (objetivo / 20) / rms)
    pico = float(np.max(np.abs(s)))
    if pico > 0.98:
        # Si para llegar al volumen hace falta pasarse, se comprime el pico en vez de recortar.
        s = np.tanh(s / pico * 2.0) / math.tanh(2.0) * 0.98
    destino = os.path.join(ASSETS, rel.replace("/", os.sep))
    wav = destino + ".tmp.wav"
    with wave.open(wav, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(FS)
        w.writeframes((np.clip(s, -1, 1) * 32000).astype(np.int16).tobytes())
    if destino.endswith(".ogg"):
        cod = ["-c:a", "libvorbis", "-q:a", "5"]
    else:
        cod = ["-c:a", "libmp3lame", "-b:a", "128k" if "musica/espacio" not in rel else "160k"]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav] + cod + [destino], check=True)
    os.remove(wav)
    return destino, objetivo


if __name__ == "__main__":
    if "--lista" in sys.argv:
        for k, e in list(SONIDOS.items()) + list(NUEVOS.items()):
            print("%-18s %s" % (k, e[0]))
        sys.exit(0)
    todos = dict(SONIDOS)
    todos.update(NUEVOS)
    pedidos = sys.argv[1:]
    if pedidos == ["--nuevos"]:
        pedidos = list(NUEVOS)
    pedidos = pedidos or list(todos)
    for k in pedidos:
        entrada = todos[k]
        rel, fn = entrada[0], entrada[1]
        dest, obj = guarda(rel, fn(), entrada[2] if len(entrada) > 2 else None)
        print("[SONIDO] %-18s %5.1f dB -> %s" % (k, obj, rel))
