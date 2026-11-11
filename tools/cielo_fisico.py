"""Replica en Python del cielo fisico de dentro (client/shaders/cielo_planeta.gdshaderinc,
cp_cielo_fisico). Sirve para tocar numeros sin abrir Godot: misma cuenta, mismos nombres.

    python tools/cielo_fisico.py

imprime el cenit y el horizonte (hacia el sol y de espaldas) a varias alturas del sol, ya
multiplicados por cp_brillo. Al mediodia el horizonte tiene que quedar cerca del ~0,95 del
cielo pintado de antes, que es la escala del terreno iluminado (ACES, blanco 6).
"""
import math

XR, XM = 800.0, 4000.0
GX = [0.41577456, 2.29428036, 6.28994508]
GW = [0.71109301, 0.27851773, 0.01038926]
BRILLO = 16.0


def chap(X, h, mu):
    c = math.sqrt(X + h)
    if mu >= 0:
        return c / (c * mu + 1.0) * math.exp(-h)
    x0 = math.sqrt(max(1 - mu * mu, 0)) * (X + h)
    return 2 * math.sqrt(x0) * math.exp(min(X - x0, 80.0)) - c / (1 - c * mu) * math.exp(-h)


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def tono(atmo_srgb):
    t = [max(lin(x), 0.002) ** 0.55 for x in atmo_srgb]
    m = max(t)
    return [x / m for x in t]


def cielo(muv, mus, cth, atmo=(0.22, 0.55, 1.0), ray=0.22, aer=0.02, ozo=1.0, g=0.76, alb=0.3):
    tR = [x * ray for x in tono(atmo)]
    tO = [x * ozo * 0.27 for x in (0.0196, 0.0568, 0.0026)]
    tMs, tMe = aer, aer * 1.11
    muv = max(muv, 0.0)
    pR = 3 / (16 * math.pi) * (1 + cth * cth)
    pM = 3 / (8 * math.pi) * ((1 - g * g) * (1 + cth * cth)) / ((2 + g * g) * max(1 + g * g - 2 * g * cth, 1e-4) ** 1.5)
    chR0, chM0 = chap(XR, 0, muv), chap(XM, 0, muv)
    s_mu = 0.5 * (mus + math.sqrt(mus * mus + 0.01))
    sR0, sM0 = chap(XR, 0, mus), chap(XM, 0, mus)
    T0 = [math.exp(-(tO[i] * sR0 + (tMe - tMs) * sM0)) / (1 + 0.75 * (1 - g * 0.5) * (tR[i] * sR0 + tMs * sM0)) for i in range(3)]
    A, Bw, S = [0.0] * 3, [0.0] * 3, [0.0] * 3
    for es_r in (True, False):
        for x, w in zip(GX, GW):
            hR = x if es_r else x * XR / XM
            hM = x * XM / XR if es_r else x
            cvR, cvM = chR0 - chap(XR, hR, muv), chM0 - chap(XM, hM, muv)
            csR, csM = chap(XR, hR, mus), chap(XM, hM, mus)
            for i in range(3):
                Tv = math.exp(-((tR[i] + tO[i]) * cvR + tMe * cvM))
                Td = math.exp(-((tR[i] + tO[i]) * csR + tMe * csM))
                tss = tR[i] * csR + tMs * csM
                tab = tO[i] * csR + (tMe - tMs) * csM
                ge = g * tMs * csM / max(tss, 1e-6)
                Tt = math.exp(-tab) / (1 + 0.75 * (1 - ge) * tss)
                F = (max(Tt - Td, 0) + alb * T0[i]) * s_mu
                sc = tR[i] * w * chR0 if es_r else tMs * w * chM0
                ph = pR if es_r else pM
                A[i] += sc * Tv * (ph * Td + F / (2 * math.pi))
                Bw[i] += sc * Tv
                S[i] += sc
    tv = [(tR[i] + tO[i]) * chR0 + tMe * chM0 for i in range(3)]
    return [BRILLO * A[i] / max(Bw[i], 1e-9) * S[i] / max(tv[i], 1e-6) * (1 - math.exp(-tv[i])) for i in range(3)]


if __name__ == "__main__":
    f = lambda v: "(%s)" % ", ".join("%.2f" % x for x in v)
    for elev in [60, 20, 8, 3, 0, -3, -8]:
        mus, c = math.sin(math.radians(elev)), math.cos(math.radians(elev))
        print("sol %3d   cenit %s   horizonte al sol %s   de espaldas %s"
              % (elev, f(cielo(1.0, mus, mus)), f(cielo(0.02, mus, c * 0.98)), f(cielo(0.02, mus, -c))))
