# ============================================================
#  ACCIONES DEL TOLMO: las crea sobre blender/tolmo.blend (con el rig ya montado),
#  las pasa por el árbitro y saca hojas de 8 fotogramas y vídeos de revisión.
#
#     E:/BLENDER/blender.exe -b blender/tolmo.blend --python blender/tolmo_animar.py -- [solo=andar,lanzar] [hojas] [videos]
#
#  Marchas (andar, carga, girar) con el motor de pasos de tolmo_anim; el resto con
#  POSES CLAVE: cada clave se calcula una sola vez (las del banco de tolmo_rig y unas
#  cuantas propias), y entre claves se mezclan los huesos (giros por slerp, posiciones
#  y la correctora del pecho en línea) con una curva de tiempo por tramo: lenta al
#  cargar, rápida al soltar. Encima van las capas de vida (respiración, parpadeos,
#  miradas) y los muelles (el saco).
# ============================================================

import bpy, os, sys, math, subprocess, importlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tolmo_anim as A
import tolmo_rig as TR
importlib.reload(A)
importlib.reload(TR)
from mathutils import Vector, Matrix, Quaternion, Euler

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOTOS = os.path.join(RAIZ, "_fotos_tolmo", "animacion")
_g = globals()
if _g.get("TOLMO_ARGS") is not None:
    ARGS = list(_g["TOLMO_ARGS"])
else:
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SOLO = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("solo=")), None)

rig = bpy.data.objects["tolmo_rig"]
cuerpo = bpy.data.objects["tolmo_cuerpo"]
FPS = A.FPS


def mallas(encendidas):
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for m in o.modifiers:
                if m.type == 'ARMATURE':
                    m.show_viewport = encendidas


# ------------------------------------------------------------
#  POSES CLAVE
# ------------------------------------------------------------

def _q(pb, x=0.0, y=0.0, z=0.0):
    """Gira un hueso en sus ejes locales (en grados), sobre lo que ya tenga."""
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = pb.rotation_quaternion @ Euler(
        (math.radians(x), math.radians(y), math.radians(z)), 'XYZ').to_quaternion()


def k_base(r):
    pass


def k_coger(r, cierra=0.0):
    """Se inclina y alarga la mano derecha al montón de piedras, delante y a la derecha."""
    pb = r.pose.bones
    for n, a in (("columna_1", -6), ("columna_2", -6), ("columna_3", -4)):
        TR._rot(pb[n], x=a)
    TR._rot(pb["cuello"], x=-14, z=-8)
    TR._rot(pb["cabeza"], x=-10)
    bpy.context.view_layer.update()
    TR._mover_control(r, "ctrl_mano.R", (0.4, 1.7, 0.45 + 0.6 * cierra), x=-45 + 20 * cierra)
    TR._rot(pb["dedos_del.R"], x=40 - 120 * cierra)
    TR._rot(pb["pulgar.R"], x=20 - 60 * cierra)
    TR._mover_control(r, "ctrl_pie.R", (0.2, 0.5, 0.0))
    TR.elegir_polo(r, "R")


def k_suelta(r):
    """Justo al soltar: el tronco se ha destorcido hacia la izquierda, el brazo derecho va delante
    y algo alto, el izquierdo atrás de contrapeso, la boca abierta."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, alza, tuerce, inclina in (("cadera", 4, 8, 0), ("columna_1", 4, 12, 3),
                                     ("columna_2", 2, 12, 3), ("columna_3", 0, 10, 2)):
        TR._rot(pb[n], x=alza)
        dl.update()
        TR.girar_mundo(r, n, 'Z', tuerce)
        TR.girar_mundo(r, n, 'Y', inclina)
    TR._rot(pb["cuello"], x=-8); dl.update()
    TR.girar_mundo(r, "cuello", 'Z', -14)
    TR._rot(pb["mandibula"], x=-30)
    dl.update()
    hr, hl = pb["humero.R"].head.copy(), pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.R", hr + Vector((-0.8, 4.4, -0.6)))
    TR._rot(pb["ctrl_mano.R"], x=-70)
    TR._rot(pb["dedos_del.R"], x=30)
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-1.2, -1.6, -3.6)))
    TR._rot(pb["ctrl_mano.L"], x=-20)
    TR._mover_control(r, "ctrl_pie.L", (-0.8, 1.9, 0.0))
    TR._mover_control(r, "ctrl_pie.R", (0.4, 0.2, 0.0))
    TR.elegir_polo(r, "R")
    TR.elegir_polo(r, "L")


def k_lanzar_medio(r):
    """A media vuelta del lanzamiento: el tronco ya casi de frente y la piedra a la altura del
    hombro, al lado. Sin esta clave el brazo iba de la carga a la suelta por el camino más corto
    y el codo cambiaba de lado (80° en un fotograma)."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, alza, tuerce in (("cadera", 6, -1), ("columna_1", 8, -2), ("columna_2", 5, -2), ("columna_3", 2, -1)):
        TR._rot(pb[n], x=alza)
        dl.update()
        TR.girar_mundo(r, n, 'Z', tuerce)
    TR._rot(pb["cuello"], x=-12); dl.update()
    TR.girar_mundo(r, "cuello", 'Z', 8)
    TR._rot(pb["mandibula"], x=-24)
    dl.update()
    hr, hl = pb["humero.R"].head.copy(), pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.R", hr + Vector((3.2, 0.8, -1.4)))
    TR._rot(pb["ctrl_mano.R"], x=-60, z=40)
    TR._rot(pb["dedos_del.R"], x=-55); TR._rot(pb["pulgar.R"], x=-35)
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-0.6, 2.0, -3.2)))
    TR._mover_control(r, "ctrl_pie.L", (-0.8, 1.9, 0.0))
    TR._mover_control(r, "ctrl_pie.R", (0.6, -0.6, 0.0))
    TR.elegir_polo(r, "R")
    TR.elegir_polo(r, "L")


def k_zarpazo_carga(r):
    """El brazo izquierdo atrás y afuera, el tronco torcido para soltarlo."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, tuerce in (("columna_1", 8), ("columna_2", 10), ("columna_3", 8)):
        TR._rot(pb[n], x=4)
        dl.update()
        TR.girar_mundo(r, n, 'Z', tuerce)
    TR._rot(pb["cuello"], x=-6); dl.update()
    TR.girar_mundo(r, "cuello", 'Z', -16)
    TR._rot(pb["mandibula"], x=-14)
    dl.update()
    hl = pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-2.8, -1.4, -2.2)))
    TR._rot(pb["ctrl_mano.L"], x=-40)
    TR._rot(pb["dedos_del.L"], x=45)
    TR.elegir_polo(r, "L")


def k_golpe(r):
    """Encaja un golpe: echa la cabeza y el pecho atrás, abre la boca y encoge un brazo."""
    pb = r.pose.bones
    for n, a in (("columna_1", 8), ("columna_2", 6), ("columna_3", 6)):
        TR._rot(pb[n], x=a)
    TR._rot(pb["cuello"], x=16, z=10)
    TR._rot(pb["cabeza"], x=14)
    TR._rot(pb["mandibula"], x=-26)
    TR._mover_control(r, "ctrl_mano.L", (-0.3, -0.5, 1.4), x=-30)
    for lado, _ in TR.LADOS:
        TR.parpadeo(pb, lado, 0.7)


def k_tambalea(r):
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, a in (("columna_1", 4), ("columna_2", 3), ("columna_3", 2)):
        TR._rot(pb[n], x=a)
        dl.update()
        TR.girar_mundo(r, n, 'Y', -5)
    TR._rot(pb["cuello"], x=-24, z=-12)
    TR._rot(pb["cabeza"], x=-12)
    TR._rot(pb["mandibula"], x=-18)
    TR._mover_control(r, "ctrl_mano.L", (-0.6, 0.3, 1.0), x=-40)
    TR._mover_control(r, "ctrl_pie.L", (-0.6, 0.2, 0.0))
    for lado, _ in TR.LADOS:
        TR.parpadeo(pb, lado, 0.6)


# La muerte (28/10, a petición del usuario: "solo se tumba de costado y cae duro, los brazos y las
# piernas rígidos como embalsamado"). Las claves son solo del cuerpo, derecho; la caída, el rebote y
# los brazos y piernas sueltos los pone `Muerte` encima (más abajo).

def k_tambalea_otro(r):
    """El tambaleo de vuelta, hacia el otro lado: el peso pasa a la derecha y da un paso atrás."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, a in (("columna_1", 3), ("columna_2", 2), ("columna_3", 1)):
        TR._rot(pb[n], x=a)
        dl.update()
        TR.girar_mundo(r, n, 'Y', 6)
    TR._rot(pb["cuello"], x=-18, z=14)
    TR._rot(pb["cabeza"], x=-8)
    TR._rot(pb["mandibula"], x=-22)
    TR._mover_control(r, "ctrl_mano.R", (0.6, 0.3, 1.0), x=-35)
    TR._mover_control(r, "ctrl_pie.R", (0.5, -0.5, 0.0))
    for lado, _ in TR.LADOS:
        TR.parpadeo(pb, lado, 0.65)


def k_rodillas(r):
    """Se le doblan las rodillas: la cadera baja, el tronco se desploma entre los brazos (las manos
    siguen apoyadas, así que se le doblan los codos) y la cabeza cuelga con la boca abierta."""
    pb = r.pose.bones
    c = pb["centro"]
    c.location = c.bone.matrix_local.to_3x3().inverted() @ Vector((0, 0.3, -1.4))
    for n, a in (("columna_1", -5), ("columna_2", -7), ("columna_3", -6)):
        TR._rot(pb[n], x=a)
    TR._rot(pb["cuello"], x=-26, z=-8)
    TR._rot(pb["cabeza"], x=-14)
    TR._rot(pb["mandibula"], x=-20)
    # manos y pies donde estaban (los controles cuelgan del centro, que ha bajado 1,4 m)
    for lado, s in TR.LADOS:
        TR._mover_control(r, "ctrl_mano." + lado, (0.5 * s, -0.4, 1.4), x=-20)
        TR._mover_control(r, "ctrl_pie." + lado, (0.4 * s, -0.3, 1.4))
        TR.parpadeo(pb, lado, 0.7)


def k_tendido(r):
    """El tronco ya muerto, derecho (la caída la pone `Muerte`): la espalda floja, el cuello echado
    atrás y de lado para que la cabeza apoye la mejilla, la mandíbula colgando."""
    pb = r.pose.bones
    c = pb["centro"]
    c.location = c.bone.matrix_local.to_3x3().inverted() @ Vector((0, 0.3, -1.4))
    TR._rot(pb["cadera"], y=6)
    for n, a, y in (("columna_1", -3, 4), ("columna_2", -6, 6), ("columna_3", -4, 5)):
        TR._rot(pb[n], x=a, y=y)
    TR._rot(pb["cuello"], x=8, z=-30)
    TR._rot(pb["cabeza"], x=4, y=-18)
    TR._rot(pb["mandibula"], x=-24)
    for lado, s in TR.LADOS:
        TR._mover_control(r, "ctrl_mano." + lado, (0.5 * s, -0.4, 1.4), x=-20)
        TR._mover_control(r, "ctrl_pie." + lado, (0.4 * s, -0.3, 1.4))
        TR.parpadeo(pb, lado, 0.88)


def _mover_mundo(r, hueso, delta):
    """Desplaza un hueso posado en el espacio de la armadura (lo de debajo le sigue)."""
    bpy.context.view_layer.update()
    p = r.pose.bones[hueso]
    p.matrix = Matrix.Translation(Vector(delta)) @ p.matrix
    bpy.context.view_layer.update()


def k_lanzar_carga(r):
    """La carga del banco, más hundida: el peso baja a la pata de atrás antes de soltar."""
    _de_banco("lanzar")(r)
    _mover_mundo(r, "cadera", (0.2, -0.35, -0.45))
    TR.girar_mundo(r, "columna_2", 'Z', -6)
    TR.elegir_polo(r, "R")


def k_seguimiento(r):
    """Después de soltar: el brazo sigue de largo cruzando por delante y abajo, el tronco se vuelca
    hacia delante y la cabeza va tras la piedra."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, alza, tuerce in (("cadera", -2, 12), ("columna_1", -8, 14), ("columna_2", -8, 14), ("columna_3", -6, 10)):
        TR._rot(pb[n], x=alza)
        dl.update()
        TR.girar_mundo(r, n, 'Z', tuerce)
    _mover_mundo(r, "cadera", (-0.2, 0.6, -0.25))
    TR._rot(pb["cuello"], x=6); dl.update()
    TR.girar_mundo(r, "cuello", 'Z', -16)
    TR._rot(pb["mandibula"], x=-32)
    dl.update()
    hr, hl = pb["humero.R"].head.copy(), pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.R", hr + Vector((-3.0, 2.6, -4.6)))
    TR._rot(pb["ctrl_mano.R"], x=-40)
    TR._rot(pb["dedos_del.R"], x=25)
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-1.0, -1.2, -4.4)))
    TR._mover_control(r, "ctrl_pie.L", (-0.8, 1.9, 0.0))
    TR._mover_control(r, "ctrl_pie.R", (0.3, 0.9, 0.0))
    TR.elegir_polo(r, "R")
    TR.elegir_polo(r, "L")


def k_zarpazo_alto(r):
    """Carga del zarpazo: el brazo izquierdo arriba y atrás, el tronco torcido y echado atrás."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, alza, tuerce in (("cadera", 6, 6), ("columna_1", 10, 10), ("columna_2", 8, 12), ("columna_3", 4, 8)):
        TR._rot(pb[n], x=alza)
        dl.update()
        TR.girar_mundo(r, n, 'Z', tuerce)
    _mover_mundo(r, "cadera", (0.1, -0.5, -0.2))
    TR._rot(pb["cuello"], x=-14); dl.update()
    TR.girar_mundo(r, "cuello", 'Z', -18)
    TR._rot(pb["mandibula"], x=-20)
    dl.update()
    hl = pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-2.6, -1.0, -0.6)))
    TR._rot(pb["ctrl_mano.L"], x=-100)
    TR._rot(pb["dedos_del.L"], x=55)
    TR.elegir_polo(r, "L")


def k_zarpazo_golpe(r, sigue=0.0):
    """El zarpazo: se tira hacia delante (la pelvis avanza, las patas se quedan) y la mano cruza
    de arriba a la izquierda hacia abajo a la derecha; `sigue` lo lleva más allá (seguimiento)."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, alza, tuerce in (("cadera", -2, -6 - 6 * sigue), ("columna_1", -6, -10 - 6 * sigue),
                            ("columna_2", -6, -12 - 6 * sigue), ("columna_3", -4, -8 - 4 * sigue)):
        TR._rot(pb[n], x=alza)
        dl.update()
        TR.girar_mundo(r, n, 'Z', tuerce)
    _mover_mundo(r, "cadera", (0.0, 0.9 + 0.3 * sigue, -0.3))
    TR._rot(pb["cuello"], x=-4); dl.update()
    TR.girar_mundo(r, "cuello", 'Z', 14)
    TR._rot(pb["mandibula"], x=-34)
    dl.update()
    hl = pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((1.2 + 1.4 * sigue, 4.2 - 0.8 * sigue, -2.8 - 1.6 * sigue)))
    TR._rot(pb["ctrl_mano.L"], x=-70 + 20 * sigue)
    TR._rot(pb["dedos_del.L"], x=50)
    TR._mover_control(r, "ctrl_mano.R", (0.3, 1.2, 0.0))
    TR._mover_control(r, "ctrl_pie.R", (0.0, 0.7, 0.0))
    TR.elegir_polo(r, "L")
    TR.elegir_polo(r, "R")


def k_zarpazo_medio(r):
    """A media vuelta del zarpazo: el brazo abierto al lado, a la altura del hombro, y el tronco
    ya de frente (sin esta clave el codo cambiaba de lado: 75° en un fotograma)."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    for n, alza in (("cadera", 2), ("columna_1", 2), ("columna_2", 1)):
        TR._rot(pb[n], x=alza)
    _mover_mundo(r, "cadera", (0.0, 0.4, -0.25))
    TR._rot(pb["cuello"], x=-10)
    TR._rot(pb["mandibula"], x=-28)
    dl.update()
    hl = pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-3.0, 1.6, -1.8)))
    TR._rot(pb["ctrl_mano.L"], x=-90, z=30)
    TR._rot(pb["dedos_del.L"], x=55)
    TR._mover_control(r, "ctrl_mano.R", (0.15, 0.6, 0.0))
    TR.elegir_polo(r, "L")


def k_golpe_fuerte(r):
    """Encaja un golpe: el cuerpo entero se va atrás y arriba, la cabeza da un latigazo y un brazo
    se levanta para cubrirse."""
    pb = r.pose.bones
    for n, a in (("columna_1", 12), ("columna_2", 10), ("columna_3", 8)):
        TR._rot(pb[n], x=a)
    _mover_mundo(r, "cadera", (0.2, -0.8, 0.25))
    TR._rot(pb["cuello"], x=22, z=14)
    TR._rot(pb["cabeza"], x=18, y=10)
    TR._rot(pb["mandibula"], x=-30)
    bpy.context.view_layer.update()
    hl = pb["humero.L"].head.copy()
    TR.poner_control(r, "ctrl_mano.L", hl + Vector((-1.0, 2.2, -1.8)))
    TR._rot(pb["ctrl_mano.L"], x=-80)
    TR.elegir_polo(r, "L")
    for lado, _ in TR.LADOS:
        TR.parpadeo(pb, lado, 0.8)


def k_sacude(r):
    pb = r.pose.bones
    TR._rot(pb["cuello"], x=-10, z=-16)
    TR._rot(pb["cabeza"], x=-8, y=-14, z=-10)
    TR._rot(pb["mandibula"], x=-12)
    for lado, _ in TR.LADOS:
        TR.parpadeo(pb, lado, 0.5)


def k_agacha(r):
    """Anticipación: se hunde y baja la cabeza antes de alzarse."""
    pb = r.pose.bones
    _mover_mundo(r, "cadera", (0, -0.2, -0.5))
    for n, a in (("columna_1", -4), ("columna_2", -5), ("columna_3", -4)):
        TR._rot(pb[n], x=a)
    TR._rot(pb["cuello"], x=-18)
    TR._rot(pb["cabeza"], x=-10)


def k_brazos_abiertos(r, ruge=0.0):
    """Erguido con los brazos abiertos (se hace grande) y, con `ruge`, la cabeza arriba y la boca
    abierta del todo."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    _de_banco("erguido")(r)
    TR._rot(pb["cuello"], x=-26 + 34 * ruge)
    TR._rot(pb["cabeza"], x=-14 + 22 * ruge)
    TR._rot(pb["mandibula"], x=-40 * ruge)
    dl.update()
    for lado, s in TR.LADOS:
        h = pb["humero." + lado].head.copy()
        TR.poner_control(r, "ctrl_mano." + lado, h + Vector((3.2 * s, 1.4, -1.2)))
        TR._rot(pb["ctrl_mano." + lado], x=-90, z=-30 * s)
        TR._rot(pb["dedos_del." + lado], x=50)
        TR._rot(pb["escapula." + lado], x=16)
        TR.elegir_polo(r, lado)


def k_puno_suelo(r):
    """Los dos puños contra el suelo, delante: se vuelca encima y el lomo se arquea."""
    pb = r.pose.bones
    for n, a in (("columna_1", -8), ("columna_2", -10), ("columna_3", -8)):
        TR._rot(pb[n], x=a)
    _mover_mundo(r, "cadera", (0, 0.5, -0.4))
    TR._rot(pb["cuello"], x=-10)
    TR._rot(pb["cabeza"], x=-8)
    TR._rot(pb["mandibula"], x=-26)
    for lado, s in TR.LADOS:
        TR._mover_control(r, "ctrl_mano." + lado, (-0.5 * s, 1.6, 0.0))
    TR.elegir_polo(r, "L")
    TR.elegir_polo(r, "R")


def _de_banco(nombre):
    return dict(TR.poses())[nombre]


CLAVES = {
    "base": k_base,
    "dormido": _de_banco("dormido"),
    "bramido": _de_banco("bramido"),
    "erguido": _de_banco("erguido"),
    "lanzar": _de_banco("lanzar"),
    "zarpazo": _de_banco("zarpazo"),
    "coger": lambda r: k_coger(r, 0.0),
    "coger_cierra": lambda r: k_coger(r, 1.0),
    "suelta": k_suelta,
    "lanzar_medio": k_lanzar_medio,
    "zarpazo_carga": k_zarpazo_carga,
    "golpe": k_golpe_fuerte,
    "sacude": k_sacude,
    "lanzar_carga": k_lanzar_carga,
    "seguimiento": k_seguimiento,
    "zarpazo_alto": k_zarpazo_alto,
    "zarpazo_golpe": lambda r: k_zarpazo_golpe(r, 0.0),
    "zarpazo_medio": k_zarpazo_medio,
    "zarpazo_sigue": lambda r: k_zarpazo_golpe(r, 1.0),
    "agacha": k_agacha,
    "brazos_abiertos": lambda r: k_brazos_abiertos(r, 0.0),
    "ruge": lambda r: k_brazos_abiertos(r, 1.0),
    "puno_suelo": k_puno_suelo,
    "tambalea": k_tambalea,
    "tambalea_otro": k_tambalea_otro,
    "rodillas": k_rodillas,
    "tendido": k_tendido,
}
_CACHE = {}


def clave(nombre):
    """Lo que vale cada hueso en la clave (matrix_basis) y la correctora; se calcula una vez."""
    if nombre not in _CACHE:
        A.soltar_acciones(rig, cuerpo)
        TR.descanso(rig)
        for pb in rig.pose.bones:
            pb.rotation_mode = 'QUATERNION'
        CLAVES[nombre](rig)
        bpy.context.view_layer.update()
        kb = A._clave_corr(cuerpo)
        _CACHE[nombre] = ({pb.name: pb.matrix_basis.copy() for pb in rig.pose.bones}, kb.value if kb else 0.0)
    return _CACHE[nombre]


def poner_mezcla(a, b, k):
    """Deja el rig entre las claves a y b (k de 0 a 1)."""
    (ma, ca), (mb, cb) = clave(a), clave(b)
    for pb in rig.pose.bones:
        A0, B0 = ma[pb.name], mb[pb.name]
        qa, qb = A0.to_quaternion(), B0.to_quaternion()
        if qa.dot(qb) < 0:
            qb = -qb
        q = qa.slerp(qb, k)
        t = A0.translation.lerp(B0.translation, k)
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = q
        pb.location = t
    kb = A._clave_corr(cuerpo)
    if kb:
        kb.value = ca + (cb - ca) * k


def _curva(tipo, u):
    u = min(max(u, 0.0), 1.0)
    if tipo == "suave":
        return u * u * (3 - 2 * u)
    # "arranca<e>": despacio al principio y rápido al final; "frena<e>": al revés. Para que dos
    # tramos enlacen a la misma velocidad, e·Δ/duración tiene que valer lo mismo a los dos lados.
    if tipo.startswith("arranca"):
        return u ** float(tipo[7:] or 2.6)
    if tipo.startswith("frena"):
        return 1 - (1 - u) ** float(tipo[5:] or 2.4)
    return u


def secuencia(claves):
    """claves: [(segundo, clave, curva hasta la siguiente)]. Devuelve t -> deja el rig en su sitio."""
    def f(r, t):
        for i in range(len(claves) - 1):
            t0, a, tipo = claves[i]
            t1, b, _ = claves[i + 1]
            if t <= t1 or i == len(claves) - 2:
                u = (t - t0) / max(t1 - t0, 1e-6)
                poner_mezcla(a, b, _curva(tipo, u))
                return
    return f


# ------------------------------------------------------------
#  CAPAS DE VIDA (sobre lo que ya hay)
# ------------------------------------------------------------

def _pulso(t, centro, ancho):
    x = (t - centro) / ancho
    return math.exp(-x * x * 4)


def vida(r, t, respira=4.2, fuerza=1.0, parpadeos=(), miradas=None):
    pb = r.pose.bones
    w = math.sin(2 * math.pi * t / respira)
    _q(pb["columna_2"], x=0.8 * w * fuerza)
    _q(pb["columna_3"], x=0.5 * w * fuerza)
    _q(pb["cabeza"], x=-0.8 * w * fuerza)
    _q(pb["saco"], x=2.5 * w * fuerza)
    c = max([_pulso(t, tp, 0.2) for tp in parpadeos] + [0.0])
    if c > 0.01:
        for lado, _ in TR.LADOS:
            _q(pb["parpado_sup." + lado], x=-62 * c)
            _q(pb["parpado_inf." + lado], x=50 * c)
    if miradas:
        x, z = miradas(t)
        _q(pb["cuello"], x=x * 0.5, z=z * 0.55)
        _q(pb["cabeza"], x=x * 0.5, z=z * 0.45)


class Curva:
    """Claves (segundo, valor) con Hermite; con periodo enlaza el final con el principio."""

    def __init__(self, claves, periodo=None):
        self.k = sorted(claves)
        self.periodo = periodo

    def __call__(self, t):
        k = self.k
        if self.periodo:
            t %= self.periodo
            k = [(a - self.periodo, v) for a, v in k[-2:]] + k + [(a + self.periodo, v) for a, v in k[:2]]
        else:
            if t <= k[0][0]:
                return k[0][1]
            if t >= k[-1][0]:
                return k[-1][1]
            k = [k[0]] + k + [k[-1]]
        for i in range(1, len(k) - 2):
            (t1, p1), (t2, p2) = k[i], k[i + 1]
            if t1 <= t <= t2:
                u = (t - t1) / max(t2 - t1, 1e-6)
                p0, p3 = k[i - 1][1], k[i + 2][1]
                m1 = (p2 - p0) * 0.5
                m2 = (p3 - p1) * 0.5
                return ((2 * u ** 3 - 3 * u ** 2 + 1) * p1 + (u ** 3 - 2 * u ** 2 + u) * m1 +
                        (-2 * u ** 3 + 3 * u ** 2) * p2 + (u ** 3 - u ** 2) * m2)
        return k[-1][1]


_MIRA_X = Curva([(0, 0), (1.2, 0), (2.0, -4), (3.2, -3), (4.2, 0), (5.2, 3), (6.5, 0), (8.0, 0)], periodo=8.0)
_MIRA_Z = Curva([(0, 0), (1.2, 0), (2.0, 22), (3.2, 18), (4.2, 0), (5.2, -20), (6.5, -16), (7.4, 0), (8.0, 0)], periodo=8.0)


# ------------------------------------------------------------
#  CATÁLOGO: nombre -> (segundos, ciclo, función, opciones)
# ------------------------------------------------------------

V_ANDAR = 2.0
V_CARGA = 6.0


def catalogo():
    paso, carga, giro = A.marchas()
    C = {}

    def marcha(nombre, m, raiz, extra=None):
        def f(r, t, m=m, raiz=raiz):
            A.YA.aplicar(r, A.pose_marcha(m, raiz, t))
            vida(r, t, respira=m.T, fuerza=0.6, parpadeos=(m.T * 0.3,))
            if extra:
                extra(r, t)
        C[nombre] = (m.T, True, f, {})

    marcha("andar", paso, A.raiz_recta(V_ANDAR))
    def embiste(r, t):
        pb = r.pose.bones
        _q(pb["mandibula"], x=-14 - 8 * math.sin(2 * math.pi * t / carga.T))
        for n, a in (("columna_1", -4), ("columna_2", -4), ("columna_3", -3)):
            _q(pb[n], x=a)
        _q(pb["cuello"], x=-6)
    marcha("carga", carga, A.raiz_recta(V_CARGA), extra=embiste)
    marcha("girar_izq", giro, A.raiz_giro(30.0 / giro.T))
    marcha("girar_der", giro, A.raiz_giro(-30.0 / giro.T))

    def reposo(r, t):
        poner_mezcla("base", "base", 0)
        vida(r, t, parpadeos=(1.1, 4.6, 6.9), miradas=lambda t: (_MIRA_X(t), _MIRA_Z(t)))
        # cambia el peso de una mano a otra
        pb = r.pose.bones
        w = math.sin(2 * math.pi * t / 8.0)
        TR.girar_mundo(r, "cadera", 'Y', 1.5 * w)
    C["reposo"] = (8.0, True, reposo, {})

    def dormido(r, t):
        poner_mezcla("dormido", "dormido", 0)
        vida(r, t, respira=5.0, fuerza=2.2)
    C["dormido"] = (5.0, True, dormido, {"suelo": True})

    sec = secuencia([(0.0, "dormido", "suave"), (0.6, "dormido", "suave"), (1.8, "base", "suave"),
                     (2.3, "bramido", "suave"), (3.1, "bramido", "suave"), (3.8, "base", "suave"), (4.0, "base", "")])

    def despertar(r, t):
        sec(r, t)
        abre = 1 - _pulso(t, 0.2, 0.9) if t < 0.6 else 1.0
        vida(r, t, fuerza=1.0, parpadeos=(0.75, 1.0))
    C["despertar"] = (4.0, False, despertar, {"suelo": True})

    sec_b = secuencia([(0.0, "base", "suave"), (0.45, "agacha", "suave"), (1.05, "brazos_abiertos", "suave"),
                       (1.35, "ruge", "suave"), (2.4, "ruge", "suave"), (2.75, "brazos_abiertos", "arranca1.5"),
                       (3.05, "puno_suelo", "suave"), (3.35, "puno_suelo", "suave"), (4.2, "base", "")])

    def bramido(r, t):
        sec_b(r, t)
        pb = r.pose.bones
        temblor = _pulso(t, 1.9, 1.0) * math.sin(2 * math.pi * 11 * t)
        _q(pb["cabeza"], x=2.0 * temblor)
        _q(pb["mandibula"], x=-4 * temblor)
        _q(pb["saco"], x=8 * temblor)
        vida(r, t, fuerza=0.5, parpadeos=(0.3, 3.4))
    C["bramido"] = (4.2, False, bramido, {"golpe": 3.05})

    sec_l = secuencia([(0.0, "base", "suave"), (0.5, "coger", "suave"), (0.8, "coger_cierra", "suave"),
                       (1.55, "lanzar_carga", "suave"), (1.8, "lanzar_carga", "arranca1.6"),
                       (2.1, "lanzar_medio", "frena1.5"), (2.4, "suelta", "frena1.6"), (2.75, "seguimiento", "suave"),
                       (3.1, "seguimiento", "suave"), (4.0, "base", "")])

    def lanzar(r, t):
        sec_l(r, t)
        vida(r, t, fuerza=0.6, parpadeos=(2.25,))
    C["lanzar"] = (4.0, False, lanzar, {"suelta": 2.25, "mano": "mano.R", "coge": 0.8})

    sec_z = secuencia([(0.0, "base", "suave"), (0.55, "zarpazo_alto", "suave"), (0.7, "zarpazo_alto", "arranca1.5"),
                       (0.92, "zarpazo_medio", "frena1.5"), (1.14, "zarpazo_golpe", "suave"),
                       (1.4, "zarpazo_sigue", "suave"), (1.6, "zarpazo_sigue", "suave"), (2.4, "base", "")])
    C["zarpazo"] = (2.4, False, lambda r, t: sec_z(r, t), {"golpe": 1.1, "mano": "mano.L"})

    sec_g = secuencia([(0.0, "base", "frena1.6"), (0.3, "golpe", "suave"), (0.5, "golpe", "suave"),
                       (0.85, "sacude", "suave"), (1.6, "base", "")])
    C["golpe"] = (1.6, False, lambda r, t: sec_g(r, t), {})

    C["muerte"] = (MUERTE_S, False, Muerte(), {"suelo": True, "golpe": T_SUELO})
    return C


# ------------------------------------------------------------
#  LA MUERTE: caída con gravedad y brazos y piernas sueltos
# ------------------------------------------------------------

# 28/10, segunda vuelta ("más dramática, más peso al caer"): se tambalea a un lado y al otro, cae de
# rodillas, aguanta un momento con la mano derecha en el suelo y el brazo temblando, el brazo cede y
# se desploma; el golpe sacude manos y pies y, al final, un último estremecimiento.
MUERTE_S = 7.0
T_CEDE = 2.2           # de rodillas: el brazo izquierdo ya cuelga muerto
T_CAE = 3.5            # el brazo derecho cede: desde aquí vuelca
T_SUELO = 4.4          # da en el suelo
T_ESTREMECE = 5.7      # el último estremecimiento
# El vuelco: hacia delante y sobre el costado izquierdo, por una línea del suelo a la altura de los
# talones (más adelante, la cadera se quedaba en alto, de rodillas y con la cara en el suelo). Con un pivote en el suelo el tronco baja en arco; girando por el centro atravesaba el
# suelo o flotaba. "baja" lo hunde de más a propósito: apoyar_en_el_suelo lo deja justo encima.
VUELCO = {"pivote": (-0.8, -2.0, 0.0), "delante": -22.0, "costado": -60.0, "tuerce": 12.0, "baja": 1.6}
# Manos y pies: puntos con masa que, vivo, siguen a su control; al caer, la fuerza se apaga y caen por
# su peso, rozan el suelo y no se alejan del hombro o la cadera más que el miembro estirado.
# control: (hueso del que cuelga, largo máximo, largo mínimo, altura de la muñeca o el tobillo)
MIEMBROS = {"ctrl_mano.L": ("humero.L", 5.9, 1.6, 0.7), "ctrl_mano.R": ("humero.R", 5.9, 1.6, 0.7),
            "ctrl_pie.L": ("muslo.L", 3.7, 1.4, 0.75), "ctrl_pie.R": ("muslo.R", 3.7, 1.4, 0.75)}
# Muerto, cada mano y pie resbala hacia fuera del cuerpo (en el suelo, lejos del tronco): si solo caía
# por su peso, quedaba debajo y el tronco se apoyaba encima, como una mesa. Cada uno a un sitio
# distinto: con los dos brazos hacia delante, paralelos, seguía pareciendo rígido. (fuera, delante) en largos
# del miembro, desde su hombro o su cadera.
ABRE = {"ctrl_mano.L": (0.5, 0.5), "ctrl_mano.R": (0.85, 0.15), "ctrl_pie.L": (0.55, 0.2), "ctrl_pie.R": (0.3, -0.85)}
# al ceder, el brazo y la pata del lado de arriba salen despedidos hacia fuera (m/s, en la armadura)
LATIGO = {"ctrl_mano.R": (3.5, -0.5, 3.0), "ctrl_pie.R": (0.3, -0.8, 0.5)}
# cuándo se suelta cada uno: el brazo izquierdo al caer de rodillas; el resto, cuando cede el derecho
SUELTA = {"ctrl_mano.L": T_CEDE, "ctrl_mano.R": T_CAE, "ctrl_pie.L": T_CAE, "ctrl_pie.R": T_CAE}


def _pon_en(p, donde):
    """Lleva un control a un punto de la armadura con su padre como esté (TR.poner_control supone el
    padre en reposo: con el centro volcado los dejaba 2 m bajo el suelo)."""
    m = p.matrix.copy()
    m.translation = donde
    p.matrix = m
    bpy.context.view_layer.update()


def _polo_flojo(r, lado, antes_dir=None, distancia=4.0, pasos=16):
    """Dónde va el polo del codo de un brazo muerto: el que menos retuerce el hombro, castigando que
    el codo apunte al suelo, y sin irse a más de 90° de `antes_dir` (si cambia de lado de golpe, el
    codo da la vuelta). Deja el polo como estaba: devuelve el punto."""
    pb = r.pose.bones
    dl = bpy.context.view_layer
    polo = pb["polo_codo." + lado]
    antes = polo.head.copy()
    h = pb["humero." + lado].head.copy()
    m = pb["ctrl_mano." + lado].head.copy()
    eje = (m - h).normalized()
    u = eje.orthogonal().normalized()
    v = eje.cross(u)
    mejor = None
    for k in range(pasos):
        a = math.tau * k / pasos
        d = u * math.cos(a) + v * math.sin(a)
        if antes_dir is not None and d.dot(antes_dir) < 0.0:
            continue
        _pon_en(polo, (h + m) * 0.5 + d * distancia)
        nota = TR.giro_hombro(r, lado) + 15.0 * max(0.0, -d.z)
        if mejor is None or nota < mejor[0]:
            mejor = (nota, (h + m) * 0.5 + d * distancia)
    _pon_en(polo, antes)
    dl.update()
    if mejor is None:
        return antes
    return mejor[1]


def _vuelco(frac):
    v = VUELCO
    P = Vector(v["pivote"])
    R = (Matrix.Rotation(math.radians(v["tuerce"] * frac), 4, 'Z')
         @ Matrix.Rotation(math.radians(v["costado"] * frac), 4, 'Y')
         @ Matrix.Rotation(math.radians(v["delante"] * frac), 4, 'X'))
    return Matrix.Translation((0, 0, -v["baja"] * frac)) @ Matrix.Translation(P) @ R @ Matrix.Translation(-P)


class Muerte:
    """t -> pose. Lleva estado (manos, pies y cabeza simulados), así que hay que llamarla en orden,
    como hace Grabacion.grabar (0, 1/FPS, 2/FPS...)."""

    def __init__(self):
        self.sec = secuencia([(0.0, "base", "suave"), (0.25, "golpe", "suave"), (0.9, "tambalea", "suave"),
                              (1.55, "tambalea_otro", "suave"), (T_CEDE, "rodillas", "suave"),
                              (T_CAE, "rodillas", "suave"), (T_SUELO, "tendido", "frena"),
                              (MUERTE_S, "tendido", "")])
        self.p, self.v, self.t, self.polo = {}, {}, -1.0, {}
        self.cabeza, self.cabeza_v = 0.0, 0.0

    @staticmethod
    def _frac(t):
        if t < T_CAE:
            return 0.0
        if t < T_SUELO:
            u = (t - T_CAE) / (T_SUELO - T_CAE)
            return u * u                                  # cae acelerando, como un peso
        w = t - T_SUELO                                   # el rebote del golpe, cada vez menor
        return 1.0 - 0.12 * math.exp(-4.0 * w) * abs(math.sin(9.0 * w))

    @staticmethod
    def _hunde(t):
        """De rodillas el brazo va cediendo (baja el pecho) y, al ceder del todo, el pecho cae de golpe."""
        if t < T_CEDE:
            return 0.0
        if t < T_CAE:
            return 0.3 * (t - T_CEDE) / (T_CAE - T_CEDE)
        return 0.3 + 0.6 * min(1.0, (t - T_CAE) / 0.18)

    def __call__(self, r, t):
        if t < self.t:                                    # otra pasada desde el principio
            self.__init__()
        dt = t - self.t if self.t >= 0 else 0.0
        self.t = t
        pb = r.pose.bones
        dl = bpy.context.view_layer
        self.sec(r, t)
        dl.update()
        c = pb["centro"]
        c.matrix = _vuelco(self._frac(t)) @ Matrix.Translation((0, 0, -self._hunde(t))) @ c.matrix
        dl.update()
        # de rodillas, aguantando: el brazo derecho y el pecho tiemblan, cada vez más
        if T_CEDE <= t < T_CAE:
            k = (t - T_CEDE) / (T_CAE - T_CEDE)
            w = math.sin(2 * math.pi * 9.0 * t) + 0.5 * math.sin(2 * math.pi * 13.7 * t)
            _q(pb["columna_3"], x=1.6 * k * w, z=1.0 * k * w)
            _q(pb["cuello"], x=2.5 * k * w)
            _q(pb["escapula.R"], z=3.0 * k * w)
            dl.update()
        # lo que quieren los músculos: el control de la clave, volcado con el cuerpo
        meta = {n: pb[n].head.copy() for n in MIEMBROS}
        if not self.p:
            self.p = {n: meta[n].copy() for n in MIEMBROS}
            self.v = {n: Vector() for n in MIEMBROS}
        if t - dt < T_CAE + 0.12 <= t:
            for n, imp in LATIGO.items():
                self.v[n] += Vector(imp)
        if t - dt < T_SUELO <= t:                         # el golpe contra el suelo los sacude
            for i, n in enumerate(MIEMBROS):
                self.v[n] += Vector((0.6 * math.sin(i * 2.1), 0.6 * math.cos(i * 1.7), 3.0))
        tronco = pb["columna_2"].head.copy()
        delante = c.matrix.to_3x3() @ Vector((0, 1, 0))
        delante.z = 0
        delante = delante.normalized() if delante.length > 1e-3 else Vector((0, 1, 0))
        for n, (raiz, largo, corto, alto) in MIEMBROS.items():
            suelta = SUELTA[n]
            if t < suelta:                                # vivo: lo sigue del todo
                self.v[n] = (meta[n] - self.p[n]) / dt if dt > 0 else Vector()
                self.p[n] = meta[n].copy()
                self.p[n].z = max(self.p[n].z, alto)
                continue
            fuerza = math.exp(-(t - suelta) / 0.25)       # muerto: la fuerza se apaga
            base = pb[raiz].head.copy()
            fuera = base - tronco
            fuera.z = 0
            fuera = fuera.normalized() if fuera.length > 1e-3 else Vector((1, 0, 0))
            kf, kd = ABRE[n]
            sitio = base + (fuera * kf + delante * kd) * largo
            h = dt / 4
            for _ in range(4):
                acel = ((meta[n] - self.p[n]) * (90.0 * fuerza) - self.v[n] * (6.0 * fuerza + 1.2)
                        + Vector((0, 0, -9.8)))
                self.v[n] += acel * h
                self.p[n] += self.v[n] * h
                if self.p[n].z < alto:                    # el suelo: no pasa, y roza
                    self.p[n].z = alto
                    if self.v[n].z < 0:
                        self.v[n].z *= -0.15
                    roce = math.exp(-14.0 * h)
                    self.v[n].x *= roce
                    self.v[n].y *= roce
                # resbala hacia fuera aunque roce (con una fuerza, el roce del suelo la anulaba)
                tira = sitio - self.p[n]
                tira.z = 0
                self.p[n] += tira * (1.0 - math.exp(-2.8 * (1.0 - fuerza) * h))
                d = self.p[n] - base                      # ni más lejos que el miembro estirado
                if d.length > largo:
                    u = d.normalized()
                    self.p[n] = base + u * largo
                    self.v[n] -= u * max(0.0, self.v[n].dot(u))
                elif d.length < corto:
                    self.p[n] = base + d.normalized() * corto
        # el último estremecimiento: la mano de arriba se crispa y vuelve a caer
        if t >= T_ESTREMECE:
            e = _pulso(t, T_ESTREMECE + 0.25, 0.5)
            self.p["ctrl_mano.R"] += Vector((0, 0, 0.35 * e))
        # antes de soltarlos, el cuerpo sobre el suelo con las manos y los pies donde ya estaban (si lo
        # sube después Grabacion, sube también los controles, que cuelgan del centro, y flotan)
        if t >= T_CAE:
            for n in MIEMBROS:
                _pon_en(pb[n], self.p[n])
            A.apoyar_en_el_suelo(r, cuerpo)
        for n in MIEMBROS:
            _pon_en(pb[n], self.p[n])
        dl.update()
        if t < T_CEDE:
            return
        # los codos, muerto: volcados con el cuerpo apuntaban al suelo y el codo de abajo lo sostenía en
        # alto como un puntal. Se busca el que menos retuerce el hombro sin apuntar abajo, y se va hacia él
        # poco a poco (si salta de un fotograma a otro, el brazo da la vuelta).
        for lado, _ in TR.LADOS:
            polo = pb["polo_codo." + lado]
            prev = self.polo.get(lado, polo.head.copy())
            hm2 = pb["humero." + lado].head + pb["ctrl_mano." + lado].head
            antes_dir = (prev - hm2 * 0.5).normalized()
            meta_polo = _polo_flojo(r, lado, antes_dir)
            self.polo[lado] = prev.lerp(meta_polo, 1.0 - math.exp(-6.0 * dt))
            _pon_en(polo, self.polo[lado])
        # flojos: las manos se vuelcan, los dedos se encogen, los pies caen de lado (cada uno desde que se
        # suelta; la mano que se crispa al final cierra los dedos un momento)
        crispa = _pulso(t, T_ESTREMECE + 0.25, 0.5) if t >= T_ESTREMECE else 0.0
        for lado, s in TR.LADOS:
            km = min(1.0, max(0.0, t - SUELTA["ctrl_mano." + lado]) / 0.8)
            kp = min(1.0, max(0.0, t - SUELTA["ctrl_pie." + lado]) / 0.8)
            _q(pb["ctrl_mano." + lado], x=35 * km, y=-40 * s * km)
            _q(pb["dedos_del." + lado], x=40 * km + (35 * crispa if lado == "R" else 0))
            _q(pb["pulgar." + lado], x=25 * km)
            _q(pb["ctrl_pie." + lado], x=-25 * kp, y=30 * s * kp)
        dl.update()
        # la cabeza, un muelle: el golpe contra el suelo la sacude y luego se queda quieta
        if t - dt < T_SUELO <= t:
            self.cabeza_v += 230.0
        h = dt / 4
        for _ in range(4):
            self.cabeza_v += (-140.0 * self.cabeza - 9.0 * self.cabeza_v) * h
            self.cabeza += self.cabeza_v * h
        _q(pb["cuello"], x=-0.35 * self.cabeza)
        _q(pb["cabeza"], x=-0.25 * self.cabeza)
        _q(pb["mandibula"], x=-0.4 * abs(self.cabeza))
        dl.update()


# ------------------------------------------------------------
#  CREAR, ÁRBITRO, HOJAS Y VÍDEOS
# ------------------------------------------------------------

LIMITES = {"alcance": 0.02, "suelo": -0.12, "salto": 20.0, "hombro": 125.0}


def crear():
    A.preparar(rig, cuerpo)
    mallas(False)
    informe = []
    for nombre, (seg, ciclo, f, op) in catalogo().items():
        if SOLO and nombre not in SOLO:
            continue
        g = A.Grabacion(rig, cuerpo, nombre, seg, ciclo)
        if op.get("suelo"):
            for m in cuerpo.modifiers:       # para medir la piel contra el suelo hace falta la malla viva
                if m.type == 'ARMATURE':
                    m.show_viewport = True
        g.grabar(f, alcance=not op.get("suelo"), suelo=op.get("suelo", False))
        mallas(False)
        act = g.accion()
        for k in ("suelta", "golpe"):
            if k in op:
                act[k] = int(round(op[k] * FPS))       # fotograma en que suelta la piedra o da el golpe
        if "mano" in op:
            act["mano"] = op["mano"]
        act["velocidad"] = {"andar": V_ANDAR, "carga": V_CARGA}.get(nombre, 0.0)
        informe.append((nombre, g.n, op))
    mallas(True)
    res = []
    for nombre, n, op in informe:
        act = bpy.data.actions[nombre]
        a = A.arbitro(rig, cuerpo, act, en_el_suelo=op.get("suelo", False))
        avisos = []
        # tumbado no apoya nada: que un brazo suelto no llegue a su control no hace patinar nada
        if a["alcance"] > LIMITES["alcance"] and not op.get("suelo"):
            avisos.append("PATINA")
        if a["suelo"] < LIMITES["suelo"]:
            avisos.append("SE HUNDE")
        if a["salto"] > LIMITES["salto"]:
            avisos.append("SALTO")
        if a["hombro"] > LIMITES["hombro"]:
            avisos.append("HOMBRO")
        res.append((nombre, n, a, avisos))
    print("\nÁRBITRO DEL TOLMO")
    for nombre, n, a, avisos in res:
        print("  %-10s %4d fot.  alcance %.3f  suelo %.3f %-24s salto %5.1f° %-24s hombro %5.1f°  %s"
              % (nombre, n, a["alcance"], a["suelo"], a["hondo_en"], a["salto"], a["salto_de"], a["hombro"],
                 " ".join("<-- " + x for x in avisos)))
    return res


def _camara(nombre):
    sc = bpy.context.scene
    cam = sc.camera
    if cam is None:
        cam = bpy.data.objects.new("cam_anim", bpy.data.cameras.new("cam_anim"))
        sc.collection.objects.link(cam)
        sc.camera = cam
    cam.data.lens = 35
    return cam


def _encuadre(cam, f, desde=(16, 14, 4)):
    centro = rig.matrix_world @ rig.pose.bones["raiz"].head + Vector((0, 0.8, 4.2))
    cam.location = centro + Vector(desde)
    cam.rotation_euler = (centro - cam.location).to_track_quat('-Z', 'Y').to_euler()


DESDE = {"andar": (19, 6, 3), "carga": (19, 6, 3), "girar_izq": (14, 14, 5), "girar_der": (14, 14, 5),
         "lanzar": (16, 15, 4), "zarpazo": (-13, 16, 3.5), "bramido": (10, 17, 3), "golpe": (12, 15, 3),
         "muerte": (17, 13, 5), "dormido": (14, 13, 5), "despertar": (14, 13, 5), "reposo": (14, 13, 4)}


_PIEDRA = {}


def _piedra():
    ob = bpy.data.objects.get("piedra_revision")
    if ob is None:
        import bmesh, random
        rnd = random.Random(5)
        bm = bmesh.new()
        for _ in range(18):
            u = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
            if u.length > 0.3:
                bm.verts.new(u.normalized() * rnd.uniform(0.55, 0.7))
        bmesh.ops.convex_hull(bm, input=list(bm.verts))
        me = bpy.data.meshes.new("piedra_revision")
        bm.to_mesh(me)
        bm.free()
        col = me.color_attributes.new("Roca", 'FLOAT_COLOR', 'CORNER')
        for d in col.data:
            d.color = (0.95, 0.95, 0.9, 1.0)
        me.materials.append(bpy.data.materials["costra"])
        ob = bpy.data.objects.new("piedra_revision", me)
        bpy.context.scene.collection.objects.link(ob)
    return ob


def _agarre():
    pb = rig.pose.bones
    mano, pulgar = pb["mano.R"], pb["pulgar.R"]
    return rig.matrix_world @ ((mano.tail + pulgar.tail) * 0.5 + (mano.tail - mano.head).normalized() * 0.2)


def piedra_en(nombre, act, f):
    """En el lanzamiento, la piedra va en la mano desde que la coge y vuela al soltarla (tiro
    parabólico con la velocidad de la mano). Solo para las hojas y los vídeos de revisión."""
    ob = _piedra()
    if nombre != "lanzar":
        ob.hide_render = True
        return
    ob.hide_render = False
    coge, suelta = int(round(0.8 * FPS)), int(act["suelta"])
    sc = bpy.context.scene
    if f < coge:
        ob.location = rig.matrix_world @ Vector((3.55, 4.65, 0.5))      # en el montón
    elif f <= suelta:
        ob.location = _agarre()
    else:
        if "v" not in _PIEDRA:
            sc.frame_set(suelta - 1)
            p0 = _agarre()
            sc.frame_set(suelta)
            p1 = _agarre()
            _PIEDRA.update(v=(p1 - p0) * FPS * 1.35, p=p1)
            sc.frame_set(f)
        dt = (f - suelta) / FPS
        ob.location = _PIEDRA["p"] + _PIEDRA["v"] * dt + Vector((0, 0, -4.9 * dt * dt))
        ob.rotation_euler = (dt * 7, dt * 4, 0)


def hojas(nombres):
    sc = bpy.context.scene
    os.makedirs(FOTOS, exist_ok=True)
    sc.render.resolution_x, sc.render.resolution_y = 640, 420
    try:
        sc.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    cam = _camara("hoja")
    salidas = []
    for nombre in nombres:
        act = bpy.data.actions[nombre]
        rig.animation_data.action = act
        llave = cuerpo.data.shape_keys
        if llave and llave.animation_data:
            llave.animation_data.action = act
        n = int(act.frame_range[1])
        fotos = []
        for i in range(8):
            f = round(i * n / (8 if act.get("ciclo") else 7))
            sc.frame_set(f)
            _encuadre(cam, f, DESDE.get(nombre, (16, 14, 4)))
            piedra_en(nombre, act, f)
            ruta = os.path.join(FOTOS, "%s_%02d.png" % (nombre, i))
            sc.render.filepath = ruta
            bpy.ops.render.render(write_still=True)
            fotos.append(ruta)
        hoja = os.path.join(FOTOS, "hoja_%s.jpg" % nombre)
        subprocess.run(["python", os.path.join(RAIZ, "tools", "hoja_fotos.py"), hoja, "4"] + fotos)
        salidas.append(hoja)
    return salidas


def videos(nombres):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 800, 520
    cam = _camara("video")
    for nombre in nombres:
        act = bpy.data.actions[nombre]
        rig.animation_data.action = act
        llave = cuerpo.data.shape_keys
        if llave and llave.animation_data:
            llave.animation_data.action = act
        n = int(act.frame_range[1])
        ciclo = bool(act.get("ciclo"))
        sc.frame_set(n)
        vuelta = rig.pose.bones["raiz"].matrix.copy()
        carpeta = os.path.join(FOTOS, "video_" + nombre)
        os.makedirs(carpeta, exist_ok=True)
        total = 2 * n if (ciclo and n < 90) else n + 1
        for f in range(total):
            k, v = (f % n, f // n) if ciclo else (f, 0)
            rig.matrix_world = vuelta if v else Matrix()
            sc.frame_set(k)
            _encuadre(cam, k, DESDE.get(nombre, (16, 14, 4)))
            piedra_en(nombre, act, k)
            sc.render.filepath = os.path.join(carpeta, "%04d.png" % f)
            bpy.ops.render.render(write_still=True)
        rig.matrix_world = Matrix()
        salida = os.path.join(FOTOS, nombre + ".mp4")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i",
                        os.path.join(carpeta, "%04d.png"), "-vf", "format=yuv420p", "-c:v", "libx264",
                        "-crf", "23", salida])
        print("vídeo:", salida)


resultado = crear()
A.cuaterniones(rig)
if bpy.app.background:
    bpy.ops.wm.save_mainfile()
if "hojas" in ARGS:
    hojas([r[0] for r in resultado])
if "videos" in ARGS:
    videos([r[0] for r in resultado])
