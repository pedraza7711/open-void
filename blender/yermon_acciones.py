# ============================================================
#  ACCIONES DEL YERMÓN CON POSES CLAVE
#
#  Reposos, pastar, alerta, bramido, sacudirse, golpe, tumbarse, tumbado,
#  levantarse y muerte. Cada una es una función t -> Pose hecha con curvas
#  suaves entre claves (Catmull-Rom: pasan por la clave sin frenar en ella,
#  como un animador que encadena poses) y capas de "vida" encima:
#  respiración, parpadeos, orejazos y coletazos. Lo secundario lo ponen
#  los muelles de yermon_anim.Toma.muelles().
# ============================================================

import math
from mathutils import Vector, Quaternion, Matrix
from yermon_anim import Pose, Q, LADOS, _s, _ventana


class Curva:
    """Claves (segundo, valor). Si hay periodo, enlaza el final con el principio."""

    def __init__(self, claves, periodo=None):
        self.k = sorted(claves, key=lambda c: c[0])
        self.periodo = periodo

    def __call__(self, t):
        k = self.k
        vec = isinstance(k[0][1], (tuple, list))
        val = (lambda v: Vector(v)) if vec else float
        if self.periodo:
            P = self.periodo
            t = t % P
            ext = [(a - P, v) for a, v in k[-2:]] + k + [(a + P, v) for a, v in k[:2]]
        else:
            if t <= k[0][0]:
                return val(k[0][1])
            if t >= k[-1][0]:
                return val(k[-1][1])
            ext = [k[0]] + k + [k[-1]]
        for i in range(1, len(ext) - 2):
            t1, t2 = ext[i][0], ext[i + 1][0]
            if t1 <= t <= t2:
                u = (t - t1) / max(t2 - t1, 1e-6)
                p0, p1, p2, p3 = (val(ext[j][1]) for j in (i - 1, i, i + 1, i + 2))
                # tangentes proporcionales a la duración de cada tramo
                m1 = (p2 - p0) * ((t2 - t1) / max(ext[i + 1][0] - ext[i - 1][0], 1e-6))
                m2 = (p3 - p1) * ((t2 - t1) / max(ext[i + 2][0] - ext[i][0], 1e-6))
                h00 = 2 * u ** 3 - 3 * u ** 2 + 1
                h10 = u ** 3 - 2 * u ** 2 + u
                h01 = -2 * u ** 3 + 3 * u ** 2
                h11 = u ** 3 - u ** 2
                return p1 * h00 + m1 * h10 + p2 * h01 + m2 * h11
        return val(k[-1][1])


def _c(v):
    return min(max(v, 0.0), 1.0)


def _pulso(t, centro, ancho):
    """Campana suave 0..1..0 alrededor de 'centro'."""
    x = (t - centro) / ancho
    return math.exp(-x * x * 4)


def ruido(t, f, semilla):
    """Temblor suave y determinista."""
    return (math.sin(2 * math.pi * f * t + semilla) * 0.6 +
            math.sin(2 * math.pi * f * 2.3 * t + semilla * 1.7) * 0.3 +
            math.sin(2 * math.pi * f * 4.1 * t + semilla * 2.9) * 0.1)


def parpadeo(P, cierre):
    for lado, s in LADOS:
        P.gira("parpado_sup." + lado, y=75 * s * cierre)
        P.gira("parpado_inf." + lado, y=-50 * s * cierre)


def orejas(P, delante=0.0, atras=0.0, caida=0.0, giro_l=0.0, giro_r=0.0):
    for lado, s in LADOS:
        extra = giro_l if lado == "L" else giro_r
        P.gira("oreja." + lado, x=caida, z=s * (90 * delante - 30 * atras) + extra)


def vida(P, t, respira=3.2, fuerza=1.0, parpadeos=(), orejazos=(), coletazos=()):
    """Lo que hace que un animal quieto no parezca una estatua."""
    r = math.sin(2 * math.pi * t / respira)
    P.mueve("cadera", (0, 0, 0.008 * r * fuerza))
    P.gira("columna_2", x=0.5 * r * fuerza)
    P.mueve("panza", (0, 0, -0.02 * r * fuerza))
    P.gira("cabeza", x=-0.6 * r * fuerza)
    c = max([_pulso(t, tp, 0.22) for tp in parpadeos] + [0.0])
    if c > 0.01:
        parpadeo(P, c)
    for tp, lado in orejazos:
        k = _pulso(t, tp, 0.18)
        P.gira("oreja." + lado, z=-25 * k * dict(LADOS)[lado], x=10 * k)
    for tp, amp in coletazos:
        P.gira("cola_1", z=amp * math.sin(2 * math.pi * (t - tp) / 0.9) * _pulso(t, tp + 0.35, 0.9))


def pie(P, ctrl, d=(0, 0, 0), x=0.0):
    """Control de pie: desplazamiento desde su reposo y giro sobre el tobillo."""
    P[ctrl] = (Q(x=x), Vector(d))


def cuello(P, c1=(0, 0, 0), c2=(0, 0, 0), cab=(0, 0, 0)):
    P.gira("cuello_1", *c1)
    P.gira("cuello_2", *c2)
    P.gira("cabeza", *cab)


# ------------------------------------------------------------
#  QUIETO
# ------------------------------------------------------------

def reposo(t, T=6.4):
    P = Pose()
    w = 2 * math.pi * t / T
    P.mueve("cadera", (0.03 * math.sin(w), 0, 0))
    P.gira("cadera", y=-1.2 * math.sin(w))
    for n in ("columna_1", "columna_2", "columna_3"):
        P.gira(n, y=0.4 * math.sin(w))
    cuello(P, (1 + 1.5 * math.sin(w + 1), 0, 3 * math.sin(w)),
           (0, 0, 4 * math.sin(w + 0.6)), (-2, 0, 2 * math.sin(w + 1.2)))
    vida(P, t, parpadeos=(2.0, 5.1), orejazos=((1.5, "L"), (4.2, "R")), coletazos=((3.0, 14),))
    return P


_MIRA = Curva([(0.0, (0, 0, 0)), (0.9, (0, 0, 0)), (1.6, (6, -3, 20)), (2.4, (4, -2, 23)),
               (3.6, (0, 0, 0)), (4.6, (2, 0, -2)), (5.3, (5, 4, -22)), (6.3, (3, 3, -19)),
               (7.3, (0, 0, 0))], periodo=8.0)


def reposo_mirar(t):
    P = Pose()
    x, y, z = _MIRA(t)
    cuello(P, (x * 0.5, y * 0.3, z * 0.35), (x * 0.3, y * 0.3, z * 0.4), (x * 0.3, y * 0.4, z * 0.3))
    P.gira("columna_3", z=z * 0.08)
    # las orejas siguen la mirada; parpadea justo al girar (como los animales)
    orejas(P, delante=0.25 * min(abs(z) / 10, 1), giro_l=-0.8 * z, giro_r=-0.8 * z)
    vida(P, t, parpadeos=(1.3, 5.0, 7.6), coletazos=((3.5, 10),))
    return P


def pastar(t, T=6.0):
    P = Pose()
    tiron = _pulso(t, 1.2, 0.35) - 0.7 * _pulso(t, 3.9, 0.4)
    lado = 6 * math.sin(2 * math.pi * t / T)
    cuello(P, (-26, 0, lado * 0.4), (-28, 0, lado * 0.6), (-16 + 9 * abs(tiron), 0, lado + 10 * tiron))
    P.gira("columna_3", x=-3)
    P.mueve("cadera", (0, 0.04, -0.02))
    mastica = 0.5 + 0.5 * math.sin(2 * math.pi * 1.5 * t)
    P.gira("mandibula", x=-7 * mastica)
    P.gira("nariz", x=-3 * mastica)
    orejas(P, caida=12, atras=0.2)
    vida(P, t, fuerza=0.8, parpadeos=(2.6,), orejazos=((4.6, "L"),), coletazos=((0.4, 12), (3.2, -10)))
    return P


# ------------------------------------------------------------
#  REACCIONES
# ------------------------------------------------------------

_SUBE = Curva([(0, 0), (0.15, -0.1), (0.45, 1.0), (2.4, 1.0), (3.0, 0)])
_PISA = Curva([(0, 0), (1.55, 0), (1.85, 1.0), (2.0, 0.85), (2.08, 0), (3.0, 0)])


def alerta(t):
    P = Pose()
    s = _SUBE(t)
    cuello(P, (12 * s, 0, 0), (8 * s, 0, 0), (6 * s, 0, 0))
    orejas(P, delante=0.7 * s)
    bufido = _pulso(t, 1.2, 0.12)
    P.gira("nariz", x=-10 * bufido)
    P.gira("cabeza", x=4 * bufido)
    # pisotón de aviso
    p = _c(_PISA(t))
    pie(P, "ctrl_mano.L", (0, 0.12 * p, 0.32 * p), x=-25 * p)
    golpe = _pulso(t, 2.1, 0.12)
    P.mueve("cadera", (0, 0, -0.03 * golpe))
    P.gira("columna_3", x=-2 * golpe)
    P.gira("cola_1", x=-10 * s)
    vida(P, t, fuerza=0.6, parpadeos=(0.4,))
    return P


_ALZA = Curva([(0, 0), (0.35, -0.35), (0.9, 1.0), (2.5, 1.0), (3.1, 0.15), (3.5, 0)])
_BOCA = Curva([(0, 0), (0.75, 0), (1.0, 1.0), (2.5, 0.95), (2.85, 0), (3.5, 0)])


def bramido(t):
    P = Pose()
    a, b = _ALZA(t), _c(_BOCA(t))
    temblor = b * ruido(t, 11, 1.3)
    # anticipación (baja la cabeza) y luego la levanta y abre la boca
    cuello(P, (16 * a + 1.2 * temblor, 0, 0), (14 * a, 0, 0), (12 * a + 1.5 * temblor, 0, 0))
    P.gira("columna_3", x=3 * a)
    P.mueve("cadera", (0, -0.05 * a, -0.03 * a))
    P.gira("mandibula", x=-32 * b - 2 * temblor)
    P.gira("nariz", x=-14 * b)
    orejas(P, atras=_c(a))
    P.gira("cola_1", x=-25 * a)
    P.gira("cola_2", x=-10 * a)
    parpadeo(P, 0.45 * b)
    return P


def sacudirse(t):
    """La sacudida nace en la cabeza y viaja por la columna hasta la grupa."""
    P = Pose()
    env = _s((t - 0.2) / 0.3) * (1 - _s((t - 1.6) / 0.6))
    for n, amp, retraso in (("cabeza", 22, 0.0), ("cuello_2", 12, 0.05), ("cuello_1", 9, 0.1),
                            ("columna_3", 7, 0.16), ("columna_2", 6, 0.22), ("columna_1", 5, 0.28)):
        e = _s((t - 0.2 - retraso) / 0.3) * (1 - _s((t - 1.6 - retraso) / 0.6))
        P.gira(n, y=amp * e * math.sin(2 * math.pi * 3.6 * (t - retraso)))
    P.mueve("cadera", (0.04 * env * math.sin(2 * math.pi * 3.6 * (t - 0.32)), 0, -0.04 * env))
    P.gira("cuello_1", x=-6 * env)
    parpadeo(P, 0.9 * env)
    orejas(P, caida=15 * env)
    return P


_EMPUJE = Curva([(0, 0), (0.08, 0.2), (0.2, 1.0), (0.45, 0.55), (0.75, -0.12), (1.05, 0.04), (1.3, 0)])


def golpe(t):
    """Golpe que llega por la izquierda: el cuerpo cede, la cabeza se aparta."""
    P = Pose()
    e = _EMPUJE(t)
    P.mueve("cadera", (0.16 * e, 0, -0.06 * abs(e)))
    P.gira("cadera", y=5 * e)
    for n in ("columna_1", "columna_2", "columna_3"):
        P.gira(n, y=-2 * e, z=-2.5 * e)
    cuello(P, (6 * e, 0, -10 * e), (5 * e, 0, -12 * e), (6 * e, -8 * e, -8 * e))
    parpadeo(P, _c(2 * e))
    orejas(P, atras=_c(e))
    P.gira("cola_1", x=-15 * max(e, 0))
    # la mano del lado hacia el que cede da un paso para no caer
    paso = _ventana(t, 0.12, 0.3, 0.55, 0.8)
    pie(P, "ctrl_mano.R", (0.25 * _s((t - 0.12) / 0.4), 0, 0.22 * paso), x=-20 * paso)
    return P


# ------------------------------------------------------------
#  ECHARSE, LEVANTARSE, MORIR
# ------------------------------------------------------------

# Postura echada: pecho y panza en el suelo, manos dobladas bajo el pecho
# (muñeca en el suelo, pie hacia atrás) y corvejones adelantados.
ECHADO = dict(cadera=-1.18, col1=1.5, mano=((0, 0.22, -0.23), -100), pata=((0, 0.62, -0.22), 78),
              ladeo=6.0)


def _echado(P, k_del, k_tra, lado=1):
    """Mezcla de de pie (0) a echado (1), delanteras y traseras por separado."""
    e = ECHADO
    for l, s in LADOS:
        d, x = e["mano"]
        pie(P, "ctrl_mano." + l, Vector(d) * k_del, x * k_del)
        d, x = e["pata"]
        abre = 0.12 * s * lado * k_tra
        pie(P, "ctrl_pie." + l, Vector(d) * k_tra + Vector((abre, 0, 0)), x * k_tra)
    P.mueve("cadera", (0, -0.1 * k_tra, e["cadera"] * k_tra))
    # arrodillado delante y la grupa aún arriba: el lomo baja hacia el pecho
    P.gira("columna_1", x=-15 * k_del * (1 - k_tra) + e["col1"] * k_tra * k_del)
    P.gira("cadera", y=e["ladeo"] * lado * k_tra * k_del)
    P.gira("cuello_1", x=8 * k_tra * k_del - 6 * k_del * (1 - k_tra))


def tumbarse(t):
    P = Pose()
    k_del = _c(Curva([(0, 0), (0.45, 0), (1.35, 1.0)])(t))
    k_tra = _c(Curva([(0, 0), (1.2, 0), (1.5, 0.15), (2.5, 1.0), (2.8, 0.97), (3.4, 1.0)])(t))
    _echado(P, k_del, k_tra)
    # antes de doblar: carga el peso atrás y baja la cabeza
    prep = _ventana(t, 0.0, 0.35, 0.6, 1.0)
    P.mueve("cadera", (0, -0.08 * prep, 0))
    cuello(P, (-10 * prep, 0, 0), (-6 * prep, 0, 0))
    vida(P, t, fuerza=0.5, parpadeos=(2.9,))
    return P


def tumbado(t, T=6.4):
    P = Pose()
    _echado(P, 1.0, 1.0)
    w = 2 * math.pi * t / T
    cuello(P, (2 * math.sin(w), 0, 6 * math.sin(w + 0.5)), (0, 0, 5 * math.sin(w + 0.9)),
           (0, 0, 3 * math.sin(w + 1.3)))
    P.gira("mandibula", x=-5 * (0.5 + 0.5 * math.sin(2 * math.pi * 1.25 * t)))   # rumia
    vida(P, t, respira=3.2, fuerza=1.4, parpadeos=(1.4, 4.4), orejazos=((3.0, "R"),), coletazos=((5.0, 8),))
    return P


def levantarse(t):
    """Como el ganado: primero la grupa, luego una mano y la otra."""
    P = Pose()
    k_tra = _c(Curva([(0, 1.0), (0.5, 1.0), (1.5, 0.0)])(t))
    k_l = _c(Curva([(0, 1.0), (1.4, 1.0), (2.0, 0.0)])(t))
    k_r = _c(Curva([(0, 1.0), (1.9, 1.0), (2.5, 0.0)])(t))
    _echado(P, 0.5 * (k_l + k_r), k_tra)
    for l, k in (("L", k_l), ("R", k_r)):
        d, x = ECHADO["mano"]
        sube = _ventana(k, 0.05, 0.4, 0.6, 0.95)
        pie(P, "ctrl_mano." + l, Vector(d) * k + Vector((0, 0.25 * sube, 0.2 * sube)), x * k)
    # impulso: cabeza adelante y abajo para levantar la grupa
    imp = _ventana(t, 0.2, 0.6, 0.9, 1.5)
    cuello(P, (-14 * imp, 0, 0), (-8 * imp, 0, 0))
    P.mueve("cadera", (0, 0.15 * imp, 0))
    vida(P, t, fuerza=0.5, parpadeos=(2.8,))
    return P


def muerte(t):
    """Se tambalea, cae de manos, cae la grupa, vuelca sobre el costado
    derecho y queda. El vuelco va en el hueso centro: la raíz no se mueve."""
    P = Pose()
    tambaleo = _ventana(t, 0.0, 0.25, 0.6, 1.0)
    k_del = _c(Curva([(0, 0), (0.5, 0), (1.2, 1.0)])(t))
    k_tra = _c(Curva([(0, 0), (1.0, 0), (1.7, 1.0)])(t))
    _echado(P, k_del, k_tra)
    P.mueve("cadera", (0.08 * tambaleo * math.sin(2 * math.pi * 1.8 * t), 0, 0))
    vuelco = min(max(Curva([(0, 0), (1.6, 0), (2.4, 1.0), (2.65, 0.93), (2.9, 1.0)])(t), 0.0), 1.05)
    ang = 78 * vuelco
    eje = Vector((0, 0, 1.05))   # centro del cuerpo ya echado
    R = Matrix.Rotation(math.radians(ang), 3, 'Y')
    P["centro"] = (Q(y=ang), eje - R @ eje + Vector((0.95 * vuelco, 0, 0)))
    # las patas se estiran al quedar de lado
    if vuelco > 0:
        for l, s in LADOS:
            for ctrl, alto in (("ctrl_mano." + l, 0.25), ("ctrl_pie." + l, 0.3)):
                q, d = P[ctrl]
                meta = Vector((0.35 * s, 0.35 if "mano" in ctrl else -0.25, alto))
                P[ctrl] = (q.slerp(Quaternion(), min(vuelco, 1.0) * 0.8), d.lerp(meta, min(vuelco, 1.0)))
    # cuello y cabeza caen hacia el suelo
    caida = _s((t - 2.0) / 0.9)
    cuello(P, (-10 * k_del, 0, -14 * caida), (-6 * k_del, 0, -16 * caida), (-4 * k_del, 0, -10 * caida))
    P.gira("mandibula", x=-10 * caida)
    parpadeo(P, _c(0.4 * tambaleo + 0.75 * caida))
    orejas(P, caida=20 * caida)
    P.mueve("panza", (0, 0, -0.03 * _pulso(t, 3.3, 0.5)))   # último aliento
    return P


def acciones():
    """nombre -> (segundos, ciclo, función de pose)."""
    return {
        "reposo": (6.4, True, reposo),
        "reposo_mirar": (8.0, True, reposo_mirar),
        "pastar": (6.0, True, pastar),
        "alerta": (3.0, False, alerta),
        "bramido": (3.5, False, bramido),
        "sacudirse": (2.6, False, sacudirse),
        "golpe": (1.3, False, golpe),
        "tumbarse": (3.4, False, tumbarse),
        "tumbado": (6.4, True, tumbado),
        "levantarse": (3.2, False, levantarse),
        "muerte": (4.0, False, muerte),
    }
