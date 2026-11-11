# ============================================================
#  ANIMACIONES DEL ESTELERO
#
#  Todo calculado, con la lógica de un animador de aves:
#   - Aleteo: la bajada dura más que la subida (es la que sostiene); el
#     brazo manda y la mano llega con retraso, así el ala hace látigo. En
#     la subida el ala se recoge (codo adelante, muñeca atrás) y se abren
#     las primarias de dentro para dejar pasar el aire; en la bajada se
#     tuerce con el borde de ataque abajo, que es lo que empuja.
#   - El cuerpo responde: sube durante la bajada y cabecea un poco; el
#     cuello lo compensa para que la cabeza vaya quieta (como en las aves).
#   - Las cintas, las raquetas y las puntas de las alas no se animan: se
#     simulan con los muelles de yermon_anim.Toma sobre lo ya grabado, con
#     un aleteo de viento encima.
#  Todo va en el sitio (la raíz no se mueve): el vuelo lo hace el juego.
#
#  Ejes de Pose.gira (los del armazón en reposo, ver yermon_anim):
#   las alas van en ejes locales con ala(), igual que el banco de poses:
#     sube = x, barre adelante = z*s, borde de ataque arriba = y*s
#   cuerpo: x levanta el morro, y alabea a la derecha, z gira a la izquierda.
# ============================================================

import math
from mathutils import Quaternion, Euler
import yermon_anim as A
from yermon_anim import Pose, LADOS, _s, _ventana

FPS = A.FPS

# (rigidez, amortiguación, desvío máximo en grados): de duro a blando hacia
# la punta, para que la onda viaje por las cintas y las raquetas
MUELLES = {
    "punta.L": (420, 26, 10), "punta.R": (420, 26, 10),
    "raqueta_1": (90, 8, 25), "raqueta_2": (70, 7, 35), "raqueta_3": (55, 5.5, 45), "raqueta_4": (45, 4.5, 50),
}
for _l, _ in LADOS:
    MUELLES["cinta_1.%s" % _l] = (80, 7, 30)
    MUELLES["cinta_2.%s" % _l] = (60, 5.5, 40)
    MUELLES["cinta_3.%s" % _l] = (45, 4.5, 50)


def periodico(t, T, semilla, armonicos=(1, 2, 3)):
    """Ruido suave que enlaza al cabo de T (frecuencias enteras)."""
    v = 0.0
    for i, k in enumerate(armonicos):
        v += math.sin(2 * math.pi * k * t / T + semilla * (1.7 + i)) / (1 + i)
    return v / 1.8


def _pulso(t, c, ancho):
    x = (t - c) / ancho
    return math.exp(-x * x * 4)


# ------------------------------------------------------------
#  PIEZAS
# ------------------------------------------------------------

REPOSO = {}   # hueso -> giro de reposo (lo rellena estelero_animar con el rig)


def local(P, hueso, x=0.0, y=0.0, z=0.0):
    """Giro en los ejes propios del hueso (los del banco de poses del rig)."""
    rq = REPOSO[hueso]
    q = Euler((math.radians(x), math.radians(y), math.radians(z)), 'XYZ').to_quaternion()
    qw = rq @ q @ rq.inverted()
    P[hueso] = (P[hueso][0] @ qw if hueso in P else qw, P.get(hueso, (None, None))[1])


def ala(P, lado, s, sube=0.0, barre=0.0, tuerce=0.0, codo=0.0, muneca=0.0, punta=0.0,
        abanico=0.0, sube_mano=0.0):
    """Mismos ángulos y sentidos que estelero_rig.ala_pose (ejes locales)."""
    local(P, "humero." + lado, x=sube, z=barre * s, y=tuerce * s)
    local(P, "antebrazo." + lado, x=sube_mano * 0.3, z=codo * s)
    local(P, "mano." + lado, x=sube_mano, z=muneca * s)
    local(P, "punta." + lado, x=sube_mano * 0.5, z=punta * s)
    local(P, "abanico." + lado, z=abanico * s)


def alas(P, **k):
    for lado, s in LADOS:
        ala(P, lado, s, **k)


def parpadeo(P, cierre):
    for lado, s in LADOS:
        P.gira("parpado_sup." + lado, y=78 * s * cierre)
        P.gira("parpado_inf." + lado, y=-52 * s * cierre)


def cola(P, abre=0.0, sube=0.0, tuerce=0.0, gira=0.0):
    P.gira("cola", x=sube, y=tuerce, z=gira)
    for lado, s in LADOS:
        P.gira("cola_ext." + lado, z=abre * s)


def cuello(P, x=0.0, y=0.0, z=0.0, cab=(0.0, 0.0, 0.0)):
    """Reparte un giro entre los tres tramos y añade el de la cabeza."""
    for n, f in (("cuello_1", 0.3), ("cuello_2", 0.35), ("cuello_3", 0.35)):
        P.gira(n, x=x * f, y=y * f, z=z * f)
    P.gira("cabeza", *cab)


def viento(P, t, T, fuerza=1.0):
    """Las cintas y las raquetas aletean con el aire (los muelles suman la inercia)."""
    for lado, s in LADOS:
        for k in (1, 2, 3):
            P.gira("cinta_%d.%s" % (k, lado), x=7 * fuerza * periodico(t, T, 3 * k + s, (3, 5, 7)),
                   z=4 * fuerza * s * periodico(t, T, 5 * k, (2, 4)))
    for k in (1, 2, 3, 4):
        P.gira("raqueta_%d" % k, x=5 * fuerza * periodico(t, T, 11 * k, (3, 4, 6)))


def respira(P, t, T):
    r = math.sin(2 * math.pi * t / T * max(1, round(T / 2.4)))
    P.mueve("torso", (0, 0, 0.003 * r))


def patas_recogidas(P, baja=0.0):
    for lado, _ in LADOS:
        P.gira("tarso." + lado, x=baja)
        P.gira("dedos." + lado, x=-baja * 0.6)


# ------------------------------------------------------------
#  ALETEO
# ------------------------------------------------------------

def _u(fase, bajada):
    """Fase deformada: 0..0.5 es la bajada (dura 'bajada' del ciclo), 0.5..1 la subida."""
    fase %= 1.0
    if fase < bajada:
        return 0.5 * fase / bajada
    return 0.5 + 0.5 * (fase - bajada) / (1 - bajada)


def aleteo(P, t, T, arriba=40.0, abajo=35.0, bajada=0.56, retraso=0.07, recoge=1.0,
           barre=0.0, tuerce=0.0, cuerpo=1.0, abanico=0.0):
    fase = t / T
    u = _u(fase, bajada)
    um = _u(fase - retraso, bajada)                 # la mano llega tarde
    medio, amp = (arriba - abajo) / 2, (arriba + abajo) / 2
    sube = medio + amp * math.cos(2 * math.pi * u)
    sube_m = (medio + amp * math.cos(2 * math.pi * um)) - sube   # lo que la mano va por detrás
    plegar = math.sin(math.pi * (um - 0.5) / 0.5) ** 2 if um > 0.5 else 0.0
    giro = -7 * math.sin(2 * math.pi * u)            # bajada: borde de ataque abajo
    alas(P, sube=sube, barre=barre - 7 * plegar * recoge, tuerce=tuerce + giro,
         codo=26 * plegar * recoge, muneca=-46 * plegar * recoge, punta=-8 * plegar * recoge,
         abanico=abanico + 9 * plegar * recoge, sube_mano=sube_m * 0.8)
    # el cuerpo sube mientras baja el ala y cabecea un poco
    alto = -0.028 * cuerpo * math.cos(2 * math.pi * (u - 0.1))
    cab = 1.6 * cuerpo * math.sin(2 * math.pi * u)
    P.mueve("centro", (0, 0, alto))
    P.gira("centro", x=cab)
    # la cabeza va quieta: el cuello deshace el cabeceo
    cuello(P, x=-cab * 1.2)
    P.mueve("cuello_1", (0, 0, -alto * 0.35))
    cola(P, sube=3 * cuerpo * math.sin(2 * math.pi * u + 1.0))
    return u


HUESOS_ALA = ("humero", "antebrazo", "mano", "punta", "abanico")


def sumar_aleteo(P, t, T, e, **k):
    """Añade un aleteo encima de lo que ya tienen las alas, con peso e (0..1)."""
    if e <= 0:
        return
    ad = Pose()
    aleteo(ad, t, T, cuerpo=0.0, **k)
    for n, (q, _) in ad.items():
        if n.split(".")[0] in HUESOS_ALA:
            q0 = P.get(n, (None, None))[0]
            qq = Quaternion().slerp(q, e)
            P[n] = ((q0 @ qq) if q0 is not None else qq, None)


# ------------------------------------------------------------
#  ACCIONES: t -> Pose
# ------------------------------------------------------------

def planeo_base(P, t, T, rafagas=1.0):
    """Alas tendidas con un pelín de diedro y lo que mueven las rachas."""
    g = periodico(t, T, 1.0)
    alas(P, sube=5 + 3 * rafagas * g, sube_mano=-3 + 2 * rafagas * periodico(t, T, 2.0), tuerce=2)
    P.gira("centro", y=3 * rafagas * periodico(t, T, 4.0), x=1.5 * rafagas * periodico(t, T, 6.0))
    P.mueve("centro", (0, 0, 0.012 * rafagas * periodico(t, T, 8.0)))
    cola(P, abre=4, gira=2 * rafagas * periodico(t, T, 9.0))
    viento(P, t, T)
    respira(P, t, T)
    patas_recogidas(P)


def batir(T=1.0):
    def f(t):
        P = Pose()
        aleteo(P, t, T)
        viento(P, t, T)
        patas_recogidas(P)
        return P
    return T, True, f


def aletazo(T=0.62):
    """Aleteo fuerte para alcanzar a la nave: más amplio, el cuerpo inclinado."""
    def f(t):
        P = Pose()
        P.gira("centro", x=-8)
        aleteo(P, t, T, arriba=50, abajo=45, bajada=0.54, recoge=1.2, tuerce=-3, cuerpo=1.4)
        cuello(P, x=8)
        viento(P, t, T, 1.4)
        patas_recogidas(P)
        return P
    return T, True, f


def planear(T=4.0):
    def f(t):
        P = Pose()
        planeo_base(P, t, T)
        cuello(P, z=6 * periodico(t, T, 12.0), x=2 * periodico(t, T, 13.0))
        parpadeo(P, max(_pulso(t, 1.1, 0.2), _pulso(t, 3.2, 0.2)))
        return P
    return T, True, f


def a_la_par(lado_nave, T=4.0):
    """Planea junto a la nave y la mira: gira el cuello y ladea la cabeza para
    verla con un ojo (las aves miran de lado). Cada tanto, un aleteo corto
    para no quedarse atrás."""
    k = 1 if lado_nave == "der" else -1

    def f(t):
        P = Pose()
        planeo_base(P, t, T, rafagas=0.7)
        mira = 1.0 - 0.35 * _pulso(t, 2.6, 0.9)        # aparta la vista un momento
        cuello(P, z=-30 * k * mira, x=4, cab=(0, 14 * k * mira, -6 * k * mira))
        # aleteo corto de ajuste a mitad del ciclo
        sumar_aleteo(P, (t - 1.5) % 0.5, 0.5, _ventana(t, 1.5, 1.7, 2.3, 2.5), arriba=18, abajo=16, recoge=0.5)
        alas(P, barre=5)
        parpadeo(P, max(_pulso(t, 0.7, 0.18), _pulso(t, 3.4, 0.18)))
        return P
    return T, True, f


def viraje(lado, T=3.0):
    k = 1 if lado == "der" else -1

    def f(t):
        P = Pose()
        planeo_base(P, t, T, rafagas=0.5)
        P.gira("centro", y=32 * k)
        # la cabeza se queda con el horizonte y mira hacia dentro del giro
        cuello(P, y=-26 * k, z=-14 * k, cab=(0, -6 * k, 0))
        ala(P, "R" if k > 0 else "L", k, codo=8, muneca=-12, sube=-4)    # el ala de dentro, algo recogida
        ala(P, "L" if k > 0 else "R", -k, sube=4, tuerce=3)
        cola(P, tuerce=10 * k, gira=-6 * k, abre=8)
        return P
    return T, True, f


def picado(T=1.2):
    def f(t):
        P = Pose()
        P.gira("centro", x=-24)
        alas(P, sube=-4, barre=-22, codo=58, muneca=-82, punta=-26, abanico=-4, tuerce=-6)
        # las alas recogidas tiemblan con el aire
        for lado, s in LADOS:
            local(P, "mano." + lado, x=2.5 * periodico(t, T, 3 + s, (4, 6)))
        cuello(P, x=12)
        cola(P, abre=-6, sube=4)
        viento(P, t, T, 1.8)
        patas_recogidas(P)
        return P
    return T, True, f


def frenar(dur=1.6):
    """Se encabrita para frenar: alas adelante y ahuecadas, dos aletazos
    contra el aire, cola en abanico y patas abajo. Empieza y acaba en planeo."""
    def f(t):
        P = Pose()
        planeo_base(P, t, 4.0, rafagas=0.3)
        e = _ventana(t, 0.0, 0.32, 1.15, 1.6)
        P.gira("centro", x=24 * e)
        cuello(P, x=-22 * e)
        alas(P, barre=22 * e, tuerce=14 * e, abanico=14 * e, sube_mano=8 * e)
        sumar_aleteo(P, t - 0.3, 0.45, _ventana(t, 0.25, 0.4, 1.0, 1.25), arriba=36, abajo=30, recoge=0.7)
        cola(P, abre=24 * e, sube=-12 * e)
        patas_recogidas(P, baja=38 * e)
        parpadeo(P, _pulso(t, 0.9, 0.18))
        return P
    return dur, False, f


def graznido(dur=1.4):
    def f(t):
        P = Pose()
        planeo_base(P, t, 4.0, rafagas=0.5)
        e = _ventana(t, 0.1, 0.35, 1.0, 1.35)
        cuello(P, x=16 * e, cab=(10 * e, 0, 0))
        abre = max(_pulso(t, 0.48, 0.22), 0.8 * _pulso(t, 0.82, 0.2))
        P.gira("mandibula", x=-24 * abre)
        P.gira("cabeza", x=4 * abre)
        parpadeo(P, 0.8 * abre)
        return P
    return dur, False, f


def rebufo(dur=1.4):
    """La estela de la nave le pega un meneo: alabeo y tirón que se amortiguan
    y un aletazo para recuperarse. Empieza y acaba en planeo."""
    def f(t):
        P = Pose()
        planeo_base(P, t, 4.0, rafagas=0.4)
        d = max(t - 0.22, 0.0)
        golpe = math.exp(-3.2 * d) * math.sin(2 * math.pi * 2.1 * d) if t > 0.22 else 0.0
        P.gira("centro", y=20 * golpe, x=-6 * golpe)
        P.mueve("centro", (0.04 * golpe, 0, -0.07 * golpe))
        # las alas reaccionan a destiempo
        ala(P, "R", 1, sube=14 * golpe, tuerce=-6 * golpe)
        ala(P, "L", -1, sube=-10 * golpe, tuerce=6 * golpe)
        cuello(P, y=-16 * golpe)              # la cabeza intenta quedarse quieta
        sumar_aleteo(P, t - 0.6, 0.5, _ventana(t, 0.55, 0.65, 1.05, 1.2), arriba=30, abajo=26, recoge=0.8)
        cola(P, abre=18 * abs(golpe), tuerce=-12 * golpe)
        parpadeo(P, _pulso(t, 0.3, 0.15))
        return P
    return dur, False, f


def acciones():
    """nombre -> (segundos, ciclo, función de pose)."""
    return {
        "batir": batir(),
        "aletazo": aletazo(),
        "planear": planear(),
        "a_la_par_der": a_la_par("der"),
        "a_la_par_izq": a_la_par("izq"),
        "viraje_der": viraje("der"),
        "viraje_izq": viraje("izq"),
        "picado": picado(),
        "frenar": frenar(),
        "graznido": graznido(),
        "rebufo": rebufo(),
    }
