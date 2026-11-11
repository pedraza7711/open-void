# ============================================================
#  ANIMACIONES DEL CAVADOR DE DUNAS
#
#  Un cuerpo sin patas se anima por su EJE: en cada instante hay un
#  camino (una polilínea de delante hacia atrás) y cada segmento se pone
#  sobre él, en su sitio a lo largo del cuerpo, como un tren en su vía.
#   - Nadar, acechar: el camino cambia de forma en el sitio (onda que
#     viaja de la cabeza a la cola). Sin root motion: el juego mueve el nodo.
#   - Reptar, salir, zambullirse: el camino está QUIETO en el mundo y el
#     cuerpo desliza por él. Así cada punto pasa por donde pasó la cabeza
#     (no patina) y el agujero por donde sale de la arena no se mueve.
#     La raíz lleva el avance de la cabeza (root motion en Godot).
#   - Encima van capas: mirar (giros que se propagan hacia la cabeza),
#     aletas que reman, snorkels, mandíbula, párpados y el timón.
#
#  Suelo: z=0 es la superficie de la arena. Enterrado, la línea del
#  vientre va a PROF (solo asoman los dientes de la quilla y los snorkels).
# ============================================================

import math
import numpy as np
from mathutils import Matrix, Vector, Quaternion, Euler

import cavador as C
import cavador_rig as CR

FPS = 30
EJE_H = 0.45          # altura media del eje sobre la línea del vientre
PROF = -1.05          # línea del vientre enterrado: asoman la quilla y los snorkels
EJE = ["cabeza"] + ["seg_%02d" % k for k in range(CR.N_SEG)] + ["cola_1", "cola_2"]

# (rigidez, amortiguación, desvío máximo en grados)
MUELLES = {"snorkel.L": (140, 9, 20), "snorkel.R": (140, 9, 20), "timon": (110, 8, 25)}


# ------------------------------------------------------------
#  TIEMPO
# ------------------------------------------------------------

def _s(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def claves(t, ks):
    """Pasa por cada (t, v) con entrada y salida suaves."""
    if t <= ks[0][0]:
        return ks[0][1]
    for (t0, v0), (t1, v1) in zip(ks[:-1], ks[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * _s((t - t0) / max(t1 - t0, 1e-6))
    return ks[-1][1]


def periodico(t, T, semilla, armonicos=(1, 2)):
    v = 0.0
    for i, k in enumerate(armonicos):
        v += math.sin(2 * math.pi * k * t / T + semilla * (1.7 + i)) / (1 + i)
    return v / 1.5


def pulso(t, c, ancho):
    x = (t - c) / ancho
    return math.exp(-x * x * 4)


# ------------------------------------------------------------
#  CAMINOS
# ------------------------------------------------------------

class Camino:
    """Polilínea densa de delante (índice 0) hacia atrás, con su largo
    acumulado y un marco que no gira de más (arriba transportado)."""

    def __init__(self, P):
        P = np.asarray(P, float)
        self.P = P
        self.a = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
        F = np.gradient(-P, axis=0)                       # hacia delante
        F /= np.linalg.norm(F, axis=1, keepdims=True)
        U = np.zeros_like(P)
        up = np.array((0, 0, 1.0)) - F[-1] * F[-1, 2]
        U[-1] = up / np.linalg.norm(up)
        for i in range(len(P) - 2, -1, -1):              # transporte desde atrás
            q = Vector(F[i + 1]).rotation_difference(Vector(F[i]))
            u = np.array(q @ Vector(U[i + 1]))
            u -= F[i] * (u @ F[i])
            U[i] = u / np.linalg.norm(u)
        self.F, self.U = F, U

    def en(self, w):
        w = float(np.clip(w, self.a[0], self.a[-1]))
        i = int(np.clip(np.searchsorted(self.a, w) - 1, 0, len(self.a) - 2))
        f = (w - self.a[i]) / max(self.a[i + 1] - self.a[i], 1e-9)
        p = self.P[i] * (1 - f) + self.P[i + 1] * f
        u = self.U[i] * (1 - f) + self.U[i + 1] * f
        return p, u / np.linalg.norm(u)

    def mas_cerca(self, punto):
        return float(self.a[np.argmin(np.linalg.norm(self.P - np.array(punto), axis=1))])


def catmull(puntos, n=700):
    sal, _ = C._camino(puntos, n)
    return sal


def recta(y0, y1, z, paso=1.0):
    return [(0.0, float(y), z) for y in np.arange(y0, y1 + 1e-6, paso)]


# ------------------------------------------------------------
#  COLOCAR EL EJE
# ------------------------------------------------------------

class Esqueleto:
    def __init__(self, rig):
        self.rig = rig
        self.R = {b.name: b.matrix_local.copy() for b in rig.data.bones}
        self.padre = {b.name: (b.parent.name if b.parent else None) for b in rig.data.bones}
        self.conectado = {b.name: b.use_connect for b in rig.data.bones}
        # cada hueso del eje por sus coordenadas de cuerpo: u (desde la punta
        # de la pala hacia atrás) y h (altura sobre la línea del vientre)
        self.uh = {}
        for n in EJE:
            b = rig.data.bones[n]
            self.uh[n] = ((C.Y_CABEZA - b.head_local.y, b.head_local.z),
                          (C.Y_CABEZA - b.tail_local.y, b.tail_local.z))
        # aguas abajo: lo que se mueve si se dobla un hueso (hacia su punta)
        self.abajo = {}
        for n in EJE:
            hijos, pila = [], [n]
            while pila:
                x = pila.pop()
                hijos.append(x)
                pila += [c.name for c in rig.data.bones[x].children if c.name in EJE]
            self.abajo[n] = hijos

    def sobre(self, camino, a_cabeza, vientre=False):
        """Matrices (espacio del armazón) de los huesos del eje. En la arena
        el camino es el EJE del cuerpo (altura fija EJE_H): así el tubo pasa
        siempre por el mismo agujero. Sobre el suelo (vientre=True) el camino
        es la línea del vientre y cada punto guarda su altura de reposo."""
        M = {}
        for n in EJE:
            (uh, hh), (ut, ht) = self.uh[n]
            if not vientre:
                hh, ht = EJE_H, EJE_H
            p0, u0 = camino.en(a_cabeza + uh)
            p1, u1 = camino.en(a_cabeza + ut)
            H = p0 + u0 * hh
            T = p1 + u1 * ht
            Y = Vector(T - H).normalized()
            Z = Vector((u0 + u1) / 2)
            Z = (Z - Y * Z.dot(Y)).normalized()
            X = Y.cross(Z)
            m = Matrix((X, Y, Z)).transposed().to_4x4()
            m.translation = Vector(H)
            M[n] = m
        return M

    def doblar(self, M, n, arriba=0.0, izquierda=0.0, giro=0.0):
        """Capa encima del camino: dobla el hueso n en sus ejes (como en el
        banco de poses) y arrastra todo lo que cuelga hacia su punta."""
        m = M[n]
        X, Y, Z = (m.col[i].xyz.normalized() for i in range(3))
        haciatras = Y.y < 0 if n != "cabeza" else False
        r = (Matrix.Rotation(math.radians(arriba), 4, X) @
             Matrix.Rotation(math.radians(-izquierda if haciatras else izquierda), 4, Z) @
             Matrix.Rotation(math.radians(giro), 4, Y))
        piv = m.translation.copy()
        T = Matrix.Translation(piv) @ r @ Matrix.Translation(-piv)
        for x in self.abajo[n]:
            M[x] = T @ M[x]

    def locales(self, M, raiz_y=0.0, extra=None):
        """De matrices del eje + giros locales del resto a (quat, loc) por hueso."""
        extra = extra or {}
        G = {}
        sal = {}
        for b in self.rig.data.bones:          # padres antes que hijos
            n = b.name
            p = self.padre[n]
            Rb = self.R[n]
            rel = (self.R[p].inverted() @ Rb) if p else Rb
            Mp = G[p] if p else Matrix.Identity(4)
            if n == "raiz":
                L = Matrix.Translation((0, raiz_y, 0))
            elif n in M:
                L = rel.inverted() @ Mp.inverted() @ M[n]
            else:
                L = extra.get(n, Matrix.Identity(4))
            q = L.to_quaternion().normalized()
            loc = Vector((0, 0, 0)) if self.conectado[n] else L.translation.copy()
            L = Matrix.Translation(loc) @ q.to_matrix().to_4x4()
            G[n] = Mp @ rel @ L
            sal[n] = (q, loc)
        return sal


def eul(x=0.0, y=0.0, z=0.0):
    return Euler((math.radians(x), math.radians(y), math.radians(z)), 'XYZ').to_matrix().to_4x4()


# ------------------------------------------------------------
#  CAPAS DE DETALLE (giros locales en los ejes de cada hueso)
# ------------------------------------------------------------

def aletas(E, fase_de_u=None, adelante=0.0, abajo=0.0):
    """Remada: adelante>0 hacia la cabeza, abajo>0 la baja. Con fase_de_u
    cada par rema a su tiempo según su sitio en el cuerpo."""
    for k in C.SEG_ALETAS:
        u = C.LARGO * 0.5 * (C.SEG[k] + C.SEG[k + 1])
        a = adelante(u) if callable(adelante) else adelante
        b = abajo(u) if callable(abajo) else abajo
        for lado, s in CR.LADOS:
            E["aleta_%d.%s" % (k, lado)] = eul(x=-b, z=a * s)


def snorkels(E, alza=0.0, gira=0.0):
    """alza>0 los pone de pie; <0 los pliega hacia atrás contra la pala."""
    for lado, s in CR.LADOS:
        E["snorkel." + lado] = eul(x=alza, z=gira * s)


def ojos(E, cierre):
    for lado, s in CR.LADOS:
        E["parpado_sup." + lado] = eul(y=75 * s * cierre)
        E["parpado_inf." + lado] = eul(y=-50 * s * cierre)


def boca(E, abre):
    E["mandibula"] = eul(x=-abre)


def timon(E, gira):
    E["timon"] = eul(y=gira)


def parpadeos(t, cuando, base=0.0):
    c = base
    for t0 in cuando:
        c = max(c, _s(1 - abs(t - t0) / 0.09))
    return c


# ------------------------------------------------------------
#  FORMAS EN EL SITIO
# ------------------------------------------------------------

def forma(lateral, vertical, z0):
    """Eje en el sitio: lateral(u) y vertical(u) en metros, con u a lo largo
    del cuerpo. Devuelve (camino, largo de la cabeza) anclado por el centro
    (el segmento 6 no se va hacia atrás cuando el cuerpo ondula)."""
    us = np.arange(-1.5, 9.0, 0.02)
    P = np.stack([np.array([lateral(u) for u in us]), C.Y_CABEZA - us,
                  z0 + np.array([vertical(u) for u in us])], 1)
    cam = Camino(P)
    a0 = float(np.interp(0.0, us, cam.a))
    u_hub = C.LARGO * 0.5 * (C.SEG[CR.HUB] + C.SEG[CR.HUB + 1])
    p, _ = cam.en(a0 + u_hub)
    P[:, 1] += (C.Y_CABEZA - u_hub) - p[1]
    return Camino(P), a0


def onda(t, T, lam, amp_cab, amp_cola, sube=0.0):
    """Onda lateral que viaja de la cabeza a la cola; crece hacia la cola."""
    def lateral(u):
        env = amp_cab + (amp_cola - amp_cab) * min(max(u / C.LARGO, 0), 1) ** 1.3
        return env * math.sin(2 * math.pi * (u / lam - t / T))

    def vertical(u):
        return sube * math.sin(2 * math.pi * (u / (lam * 1.5) - t / T) + 1.0)
    return lateral, vertical


# ------------------------------------------------------------
#  LA BRECHA: camino quieto para salir, alzarse y zambullirse
# ------------------------------------------------------------

ARCO = [(5.95, 0.55), (6.45, 1.45), (7.1, 2.0), (7.85, 2.12), (8.5, 1.85), (9.0, 1.3),
        (9.5, 0.5), (9.95, -0.3), (10.6, -0.9)]
# a dónde va el arco en el golpe (misma cantidad de puntos)
GOLPE = [(6.2, 0.65), (7.05, 1.35), (8.05, 1.55), (9.1, 1.2), (9.85, 0.7), (10.2, 0.25),
         (10.45, -0.2), (10.65, -0.6), (11.0, -0.9)]


def brecha(golpe=0.0, respira=0.0):
    arco = [(y + (yg - y) * golpe, z + (zg - z) * golpe + respira * math.sin(i / 3.0))
            for i, ((y, z), (yg, zg)) in enumerate(zip(ARCO, GOLPE))]
    puntos = recta(-14.4, 3.6, PROF) + [(0, 4.6, -0.95), (0, 5.4, -0.35)] + \
        [(0, y, z) for y, z in arco] + recta(11.4, 28.4, PROF)
    return Camino(catmull(puntos[::-1]))   # de delante hacia atrás


_B0 = brecha()
A0 = _B0.mas_cerca((0, C.Y_CABEZA, PROF))         # la cabeza al empezar
A_ALZADO = _B0.mas_cerca((0, 8.5, 1.85))          # la cabeza alzada
A_DENTRO = _B0.mas_cerca((0, 11.9, PROF)) - C.LARGO - 0.2   # todo dentro y recto


def raiz_de(camino, a_cabeza):
    return float(camino.en(a_cabeza)[0][1] - C.Y_CABEZA)


# ------------------------------------------------------------
#  ACCIONES: nombre -> (segundos, ciclo, suelo, f(t) -> (camino, a, raiz_y, extra, capas))
#   suelo: "enterrado" (el eje no sale), "superficie" (apoya en z=0) o
#   "brecha" (cruza la arena solo por los agujeros de AGUJEROS)
# ------------------------------------------------------------

def _enterrado_quieto(E):
    snorkels(E, alza=10)
    aletas(E, adelante=-40, abajo=-8)
    ojos(E, 1.0)


def nadar(T=1.4, lam=4.4, amp=(0.1, 0.4), nombre="nadar"):
    def f(t):
        lat, ver = onda(t, T, lam, amp[0], amp[1], sube=0.03)
        cam, a = forma(lat, ver, PROF)
        E = {}
        snorkels(E, alza=-38)
        ojos(E, 1.0)
        fase = lambda u: 2 * math.pi * (u / lam - t / T)
        aletas(E, adelante=lambda u: 32 * math.sin(fase(u) + math.pi / 2), abajo=lambda u: 6 * math.sin(fase(u)))
        timon(E, 18 * math.sin(fase(C.LARGO * 0.96) + 0.6))
        return cam, a, 0.0, E, []
    return f


def acechar(T=4.0):
    def f(t):
        resp = 0.012 * math.sin(2 * math.pi * t / T)
        cam, a = forma(lambda u: 0.0, lambda u: resp * math.sin(math.pi * min(max(u / C.LARGO, 0), 1)), PROF)
        E = {}
        _enterrado_quieto(E)
        snorkels(E, alza=10 + 4 * periodico(t, T, 1), gira=12 * periodico(t, T, 3))
        capas = [("cabeza", 2.0 * periodico(t, T, 5), 1.5 * periodico(t, T, 2), 0.0)]
        return cam, a, 0.0, E, capas
    return f


def reptar(T=2.0, lam=4.0, amp=0.22):
    """Por roca o suelo duro (cañones), sobre la superficie: ondulación
    lateral de serpiente. El camino está quieto y el cuerpo desliza un
    periodo entero en cada ciclo, así que no patina."""
    us = np.arange(-30.0, 30.0, 0.02)
    P = np.stack([amp * np.sin(2 * math.pi * (C.Y_CABEZA - us) / lam), C.Y_CABEZA - us, np.zeros_like(us)], 1)
    cam = Camino(P)
    i0 = int(np.argmin(np.abs(us)))
    a0 = float(cam.a[i0])
    # largo de camino de un periodo
    periodo = float(np.interp(lam, us - us[0], cam.a)) - float(cam.a[0])

    def f(t):
        a = a0 - periodo * t / T
        E = {}
        snorkels(E, alza=-5)
        ojos(E, parpadeos(t, (0.7,)))
        aletas(E, adelante=lambda u: 28 * math.sin(2 * math.pi * (u / lam - t / T)),
               abajo=lambda u: 4 + 6 * math.cos(2 * math.pi * (u / lam - t / T)))
        timon(E, 12 * math.sin(2 * math.pi * (C.LARGO / lam - t / T)))
        return cam, a, lam * t / T, E, [], True
    return f, lam / T


def salir(dur=2.8):
    def f(t):
        d = claves(t, [(0.0, 0.0), (0.35, 0.0), (2.5, A0 - A_ALZADO), (dur, A0 - A_ALZADO)])
        a = A0 - d
        cam = _B0
        E = {}
        alza = claves(t, [(0, 10), (0.4, -30), (1.2, -30), (1.9, 15), (dur, 10)])
        snorkels(E, alza=alza)
        cabeza_z = cam.en(a)[0][2] + 0.4
        ojos(E, 1.0 - _s((cabeza_z - 0.4) / 0.3) + parpadeos(t, (2.55,)))
        boca(E, 10 * pulso(t, 1.6, 0.8))
        rema = claves(t, [(0, 0), (0.4, 1), (2.2, 1), (2.7, 0.25)])
        aletas(E, adelante=lambda u: -40 + 45 * rema * (0.5 + 0.5 * math.sin(t * 13 - u)),
               abajo=lambda u: -8 + 18 * rema)
        capas = [("cabeza", claves(t, [(0, 0), (1.6, 6), (2.5, 0)]), 0.0, 0.0)]
        return cam, a, raiz_de(cam, a), E, capas
    return f


def _mirar(t, T):
    """Capas de mirar alrededor con el cuello (los tres primeros segmentos)."""
    # todo vale 0 en t=0: así enlaza con salir, golpe y respingo
    gira = 26 * math.sin(2 * math.pi * t / T) + 6 * math.sin(4 * math.pi * t / T)
    sube = 5 * math.sin(4 * math.pi * t / T)
    return [("seg_02", 0.0, gira * 0.25, 0.0), ("seg_01", 0.0, gira * 0.3, 0.0),
            ("seg_00", sube * 0.4, gira * 0.25, 0.0), ("cabeza", sube, gira * 0.2, gira * 0.1)]


def alzado(T=3.6):
    def f(t):
        cam = brecha(respira=0.02 * math.sin(2 * math.pi * t / T))
        a = A_ALZADO
        E = {}
        snorkels(E, alza=10 + 6 * periodico(t, T, 2), gira=10 * periodico(t, T, 4))
        ojos(E, parpadeos(t, (0.9, 2.6)))
        boca(E, 4 * max(0.0, math.sin(2 * math.pi * t / T * 2)))
        aletas(E, adelante=lambda u: -10 + 8 * math.sin(2 * math.pi * t / T + u), abajo=10)
        return cam, a, raiz_de(_B0, a), E, _mirar(t, T)
    return f


def golpe(dur=1.7):
    """Embiste con la pala: se recoge hacia atrás, golpea adelante y abajo y
    vuelve. Los ojos se cierran en el impacto."""
    def f(t):
        g = claves(t, [(0, 0), (0.4, -0.45), (0.62, 1.0), (0.8, 1.0), (1.5, 0.0), (dur, 0.0)])
        cam = brecha(golpe=g)
        a = A_ALZADO
        E = {}
        snorkels(E, alza=claves(t, [(0, 10), (0.45, 18), (0.62, -30), (1.0, -30), (dur, 10)]))
        ojos(E, claves(t, [(0, 0), (0.55, 0), (0.6, 1), (0.85, 1), (1.0, 0), (dur, 0)]))
        boca(E, claves(t, [(0, 0), (0.4, 12), (0.6, 0), (1.1, 0), (dur, 0)]))
        aletas(E, adelante=claves(t, [(0, -10), (0.4, 25), (0.62, -35), (dur, -10)]), abajo=10)
        capas = [("cabeza", claves(t, [(0, 0), (0.4, 12), (0.62, -8), (0.85, -6), (dur, 0)]), 0.0, 0.0)]
        return cam, a, raiz_de(_B0, a), E, capas
    return f


def respingo(dur=1.2):
    """Al recibir un disparo: se encoge hacia atrás, cierra todo y vuelve."""
    def f(t):
        g = claves(t, [(0, 0), (0.18, -0.42), (0.45, -0.36), (dur, 0.0)])
        cam = brecha(golpe=g)
        a = A_ALZADO
        E = {}
        snorkels(E, alza=claves(t, [(0, 10), (0.12, -38), (0.6, -38), (dur, 10)]))
        ojos(E, claves(t, [(0, 0), (0.08, 1), (0.6, 1), (0.8, 0), (dur, 0)]))
        aletas(E, adelante=claves(t, [(0, -10), (0.22, -45), (dur, -10)]), abajo=10)
        sac = 6 * math.sin(t * 40) * math.exp(-t * 5)
        capas = [("seg_02", 0.0, sac, 0.0), ("cabeza", claves(t, [(0, 0), (0.15, 12), (dur, 0)]), -sac, 0.0)]
        return cam, a, raiz_de(_B0, a), E, capas
    return f


def zambullirse(dur=3.4):
    def f(t):
        d = claves(t, [(0.0, 0.0), (0.25, 0.0), (3.2, A_ALZADO - A_DENTRO), (dur, A_ALZADO - A_DENTRO)])
        a = A_ALZADO - d
        cam = _B0
        E = {}
        snorkels(E, alza=claves(t, [(0, 10), (0.5, -38), (dur, -38)]))
        cabeza_z = cam.en(a)[0][2] + 0.3
        ojos(E, max(_s((0.5 - cabeza_z) / 0.3), parpadeos(t, (0.2,))))
        aletas(E, adelante=claves(t, [(0, -10), (0.6, -42), (dur, -40)]), abajo=claves(t, [(0, 10), (0.6, -8), (dur, -8)]))
        capas = []
        return cam, a, raiz_de(cam, a), E, capas
    return f


def agujeros():
    """Dónde cruza el eje la arena en la brecha (dos agujeros, quietos)."""
    sal = []
    P = _B0.P + _B0.U * EJE_H                     # el eje, no el vientre
    for i in range(len(P) - 1):
        z0, z1 = P[i][2], P[i + 1][2]
        if (z0 < 0) != (z1 < 0):
            f = z0 / (z0 - z1)
            sal.append([float(P[i][0] + (P[i + 1][0] - P[i][0]) * f), float(P[i][1] + (P[i + 1][1] - P[i][1]) * f)])
    return sal


def acciones():
    rep, v_rep = reptar()
    return {
        "nadar": (1.4, True, "enterrado", nadar(), {"velocidad": 3.0}),
        "nadar_rapido": (0.9, True, "enterrado", nadar(T=0.9, lam=4.8, amp=(0.12, 0.5)), {"velocidad": 7.0}),
        "acechar": (4.0, True, "enterrado", acechar(), {}),
        "reptar": (2.0, True, "superficie", rep, {"velocidad": v_rep}),
        "salir": (2.8, False, "brecha", salir(), {}),
        "alzado": (3.6, True, "brecha", alzado(), {}),
        "golpe": (1.7, False, "brecha", golpe(), {}),
        "respingo": (1.2, False, "brecha", respingo(), {}),
        "zambullirse": (3.4, False, "brecha", zambullirse(), {}),
    }
