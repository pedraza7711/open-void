# KIT DE LAS RUINAS: las piezas con que server/ruinas.js monta, de una semilla, cada una de las tres
# ruinas de un planeta (los POI de Cities.generatePOIs): el SILO DE EXTRACCION abandonado (outpost),
# los RESTOS DEL CARGUERO (wreck) y la ESTACION METEOROLOGICA caida (station_ruin). Mismo sistema que
# los pueblos (tools/blender_pueblo_kit.py: G, objeto_blando, _une_materiales, exporta), prefijo ru_:
#   client/assets/ruinas/ru_<pieza>.glb  +  kit.json  (copia en server/ruinas_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_ruinas_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()            # o ns["genera_solo"](["ru_silo_a", ...]) / ns["construye_todo"](["..."])
#
# COORDENADAS: las de los pueblos. Ejes de GODOT (x, y arriba, z), metros, origen en el centro de la
# huella a ras de suelo, frente a -Z. El generador gira en cualquier angulo (`a`) y escala un poco (`s`).
# Las ruinas NO allanan el terreno: cada pieza se asienta en la cota mas baja de su huella, asi que
# las grandes llevan una RAIZ (zocalo, escombro o casco enterrado) hasta 1,5-2 m bajo el suelo para
# que en una ladera no se vea el hueco por debajo.
#
# EL ESTILO: low-poly de aristas algo blandas, como los pueblos, pero gastado: hormigon viejo con
# manchas, chapa oxidada en tres tonos, casco de nave quemado, cristales rotos (oscuros), hierros que
# asoman, escombro. Nada brilla salvo la BALIZA de emergencia de la estacion (aun parpadea) y las
# brasas del CAMPAMENTO de chatarreros.
#
# ANCLAS: luz [x, y, z, r, g, b, alcance] (la pone el cliente de noche) y baliza [x, y, z].

import bpy
import bmesh
import json
import math
import os
import random
from mathutils import Vector, Matrix

_D = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_kit.py", encoding="utf-8").read(), _D)
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
plato = _D["plato"]

SALIDA = r"E:\naves mmo\client\assets\ruinas"
SERVIDOR = r"E:\naves mmo\server\ruinas_kit.json"
os.makedirs(SALIDA, exist_ok=True)
_D["SALIDA"] = SALIDA

MT.update({
    "hormigon_viejo": material("ru_hormigon_viejo", (0.52, 0.50, 0.46), 0.95),
    "hormigon_mancha": material("ru_hormigon_mancha", (0.38, 0.36, 0.33), 0.95),
    "hormigon_roto": material("ru_hormigon_roto", (0.62, 0.59, 0.53), 0.95),
    "oxido_claro": material("ru_oxido_claro", (0.58, 0.32, 0.16), 0.95, 0.2),
    "oxido_osc": material("ru_oxido_osc", (0.30, 0.16, 0.09), 0.95, 0.2),
    "chapa": material("ru_chapa", (0.44, 0.45, 0.44), 0.7, 0.5),
    "chapa_pintada": material("ru_chapa_pintada", (0.60, 0.50, 0.22), 0.8, 0.2),
    "chapa_verde": material("ru_chapa_verde", (0.28, 0.36, 0.30), 0.8, 0.2),
    "casco_nave": material("ru_casco_nave", (0.62, 0.63, 0.62), 0.6, 0.3),
    "casco_quemado": material("ru_casco_quemado", (0.22, 0.21, 0.20), 0.85, 0.2),
    "hollin": material("ru_hollin", (0.07, 0.07, 0.07), 1.0),
    "franja_aviso": material("ru_franja_aviso", (0.72, 0.52, 0.10), 0.8),
    "rojo_desvaido": material("ru_rojo_desvaido", (0.50, 0.20, 0.15), 0.85),
    "blanco_sucio": material("ru_blanco_sucio", (0.70, 0.69, 0.64), 0.8),
    "cristal_roto": material("ru_cristal_roto", (0.06, 0.08, 0.09), 0.2, 0.3),
    "tierra": material("ru_tierra", (0.36, 0.29, 0.22), 1.0),
    "tierra_osc": material("ru_tierra_osc", (0.22, 0.18, 0.14), 1.0),
    "roca": material("ru_roca", (0.45, 0.43, 0.40), 0.95),
    "musgo": material("ru_musgo", (0.27, 0.33, 0.18), 1.0),
    "lona_vieja": material("ru_lona_vieja", (0.42, 0.40, 0.30), 0.95),
    "ceniza": material("ru_ceniza", (0.19, 0.18, 0.17), 1.0),
    # lo que brilla se queda en su material
    "brasa": material("ru_brasa", (1.0, 0.40, 0.10), 0.5, 0.0, (1.0, 0.32, 0.06), 6.0),
    "baliza_roja": material("ru_baliza_roja", (1.0, 0.15, 0.08), 0.4, 0.0, (1.0, 0.10, 0.04), 8.0),
})
UNIDOS.update({
    "hormigon_viejo": (0.8, 0.55), "hormigon_mancha": (0.85, 0.5), "hormigon_roto": (0.8, 0.45),
    "oxido_claro": (0.85, 0.4), "oxido_osc": (0.95, 0.35), "chapa": (0.8, 0.45), "chapa_pintada": (0.8, 0.5),
    "chapa_verde": (0.85, 0.45), "casco_nave": (0.78, 0.45), "casco_quemado": (0.95, 0.3), "hollin": (1.0, 0.1),
    "franja_aviso": (0.8, 0.5), "rojo_desvaido": (0.85, 0.45), "blanco_sucio": (0.75, 0.5),
    "cristal_roto": (1.0, 0.1), "tierra": (0.9, 0.2), "tierra_osc": (0.95, 0.15), "roca": (0.85, 0.35),
    "musgo": (0.9, 0.1), "lona_vieja": (0.8, 0.4), "ceniza": (0.9, 0.2),
})
# Aristas blandas: el hormigon, la tierra y la roca.
_D["ADOBE"] = {"hormigon_viejo", "hormigon_mancha", "hormigon_roto", "tierra", "tierra_osc", "roca"}
_D["MAT_UNIDO"] = material("ru_unido", (1.0, 1.0, 1.0), 0.85)

COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
for _t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
    _t.clear()

BISEL = 0.09
OXIDOS = ("oxido_claro", "oxido_osc", "chapa")


# ============================================================ primitivas libres

def rot(yaw=0.0, pitch=0.0, roll=0.0):
    """Giro en grados (ejes de Godot): yaw alrededor de Y, pitch de X, roll de Z."""
    return (Matrix.Rotation(math.radians(yaw), 3, 'Y') @ Matrix.Rotation(math.radians(pitch), 3, 'X')
            @ Matrix.Rotation(math.radians(roll), 3, 'Z'))


class M:
    """Marco libre (centro + giro) para escribir trozos inclinados, caidos o volcados."""

    def __init__(self, c=(0.0, 0.0, 0.0), R=None):
        self.c = Vector(c)
        self.R = R if R is not None else Matrix.Identity(3)

    def p(self, x, y, z):
        v = self.R @ Vector((x, y, z)) + self.c
        return (v.x, v.y, v.z)

    def hijo(self, c=(0.0, 0.0, 0.0), R=None):
        return M(self.p(*c), self.R @ (R if R is not None else Matrix.Identity(3)))


def caja(g, m, x0, x1, y0, y1, z0, z1, k):
    """Caja en el marco m (puede ir girada)."""
    g.hexa([m.p(x0, y0, z1), m.p(x1, y0, z1), m.p(x1, y0, z0), m.p(x0, y0, z0),
            m.p(x0, y1, z1), m.p(x1, y1, z1), m.p(x1, y1, z0), m.p(x0, y1, z0)], k)


def tubo(g, m, p0, p1, r, k, lados=6, r1=None):
    g.tubo(m.p(*p0), m.p(*p1), r, k, lados=lados, r1=r1)


def cil(g, m, cx, y0, cz, r0, r1, h, k, lados=14):
    """Cilindro con el eje en la Y del marco."""
    g.tubo(m.p(cx, y0, cz), m.p(cx, y0 + h, cz), r0, k, lados=lados, r1=r1)


def poli(g, m, pts, e, k):
    """Placa de contorno (u, v) en el plano XY del marco, con grueso e en Z (centrada)."""
    p = g.p
    b = len(p.v)
    n = len(pts)
    for z in (-e / 2, e / 2):
        for (u, v) in pts:
            p.v.append(g._v(*m.p(u, v, z)))
    p.f.append((list(range(b + n - 1, b - 1, -1)), g.i(k)))
    p.f.append((list(range(b + n, b + 2 * n)), g.i(k)))
    for j in range(n):
        j2 = (j + 1) % n
        p.f.append(([b + j, b + j2, b + n + j2, b + n + j], g.i(k)))


def dentado(rnd, w, h, n=7, mordisco=0.35):
    """Contorno de una chapa o un trozo de muro roto: rectangulo w x h con el borde de arriba mordido."""
    pts = [(-w / 2, 0.0), (w / 2, 0.0)]
    for i in range(n, -1, -1):
        u = -w / 2 + w * i / n
        pts.append((u, h * (1.0 - rnd.uniform(0.0, mordisco))))
    return pts


def roca(g, m, cx, cy, cz, sx, sy, sz, k, semilla, n=16, plano=True):
    """Roca o pella de escombro facetada (envolvente convexa de puntos al azar)."""
    rnd = random.Random(semilla)
    bm = bmesh.new()
    for _ in range(n):
        u = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if u.length < 0.25:
            continue
        u.normalize()
        u *= rnd.uniform(0.72, 1.0)
        y = u.y * sy
        if plano:
            y = max(y, -sy * 0.35)
        bm.verts.new((u.x * sx, y, u.z * sz))
    bmesh.ops.convex_hull(bm, input=list(bm.verts))
    usados = [v for v in bm.verts if v.link_faces]
    idx = {}
    p = g.p
    for v in usados:
        idx[v] = len(p.v)
        p.v.append(g._v(*m.p(cx + v.co.x, cy + v.co.y, cz + v.co.z)))
    for f in bm.faces:
        p.f.append(([idx[v] for v in f.verts], g.i(k)))
    bm.free()


def hierros(g, m, rnd, x0, x1, y, z, n=4, largo=1.2):
    """Ferralla que asoma de un hormigon roto."""
    for i in range(n):
        x = x0 + (x1 - x0) * (i + 0.5) / n + rnd.uniform(-0.1, 0.1)
        dx, dz = rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4)
        tubo(g, m, (x, y - 0.2, z), (x + dx, y + largo * rnd.uniform(0.5, 1.0), z + dz), 0.025, "oxido_osc", lados=4)


def escombro_monton(g, m, rnd, cx, cz, r, n=7, k=("hormigon_roto", "hormigon_viejo", "hormigon_mancha")):
    for i in range(n):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, r)
        s = rnd.uniform(0.3, 0.9) * (1.2 - d / max(r, 0.01) * 0.5)
        roca(g, m, cx + math.cos(a) * d, s * 0.25, cz + math.sin(a) * d, s * rnd.uniform(0.8, 1.5), s * 0.6,
             s * rnd.uniform(0.8, 1.5), rnd.choice(k), rnd.randint(1, 99999), n=10)


def raiz(g, m, x0, x1, z0, z1, k="tierra_osc", hondo=1.6):
    """Lo enterrado: una losa de tierra que baja bajo la pieza (no se ve en llano)."""
    caja(g, m, x0, x1, -hondo, -0.12, z0, z1, k)


def celosia(g, m, a, b, ancho, k, pasos=6, r=0.06, lados=4):
    """Viga de celosia de 4 cordones entre a y b (puntos del marco), seccion cuadrada `ancho`."""
    A, B = Vector(a), Vector(b)
    d = (B - A)
    eje = d.normalized()
    aux = Vector((0, 1, 0)) if abs(eje.y) < 0.9 else Vector((1, 0, 0))
    u = eje.cross(aux).normalized() * (ancho / 2)
    w = eje.cross(u).normalized() * (ancho / 2)
    esq = [u + w, u - w, -u - w, -u + w]
    for e in esq:
        tubo(g, m, tuple(A + e), tuple(B + e), r, k, lados=lados)
    for i in range(pasos):
        p0 = A + d * (i / pasos)
        p1 = A + d * ((i + 1) / pasos)
        for j in range(4):
            e0, e1 = esq[j], esq[(j + 1) % 4]
            tubo(g, m, tuple(p0 + e0), tuple(p1 + e1), r * 0.6, k, lados=lados)
        for j in range(4):
            tubo(g, m, tuple(p1 + esq[j]), tuple(p1 + esq[(j + 1) % 4]), r * 0.6, k, lados=lados)


def perfil_super(a, b, n=20, pot=3.0):
    """Seccion de casco (superelipse) semiejes a (ancho) y b (alto)."""
    out = []
    for i in range(n):
        t = math.tau * i / n
        c, s = math.cos(t), math.sin(t)
        out.append((a * math.copysign(abs(c) ** (2 / pot), c), b * math.copysign(abs(s) ** (2 / pot), s)))
    return out


def casco_tramo(g, m, perfil, z0, z1, e, k, rnd, faltan=(), roto0=0.0, roto1=0.0, k_dentro=None):
    """Tramo de casco hueco entre z0 y z1 con la seccion `perfil` y grueso e. Los segmentos de
    `faltan` no estan (boquete); roto0/roto1 muerden los bordes (casco partido)."""
    n = len(perfil)
    # cuanto muerde la rotura en cada vertice del perfil: los dos segmentos que lo comparten
    # cortan a la misma altura, y el borde queda en sierra (no en almenas)
    r0 = [rnd.uniform(0, roto0) * (rnd.random() < 0.8) for _ in range(n)]
    r1 = [rnd.uniform(0, roto1) * (rnd.random() < 0.8) for _ in range(n)]
    for j in faltan:            # el boquete muerde tambien a sus vecinos
        r1[j] = r1[(j + 1) % n] = max(r1[j], roto1 * 0.8, (z1 - z0) * 0.25)
    def dentro(q):
        l = math.hypot(q[0], q[1]) or 1.0
        return (q[0] - q[0] / l * e, q[1] - q[1] / l * e)
    for j in range(n):
        if j in faltan:
            continue
        j2 = (j + 1) % n
        a, b = perfil[j], perfil[j2]
        za, zb2 = z0 + r0[j], z0 + r0[j2]
        ya, yb = z1 - r1[j], z1 - r1[j2]
        ai, bi = dentro(a), dentro(b)
        g.hexa([m.p(a[0], a[1], za), m.p(b[0], b[1], zb2), m.p(bi[0], bi[1], zb2), m.p(ai[0], ai[1], za),
                m.p(a[0], a[1], ya), m.p(b[0], b[1], yb), m.p(bi[0], bi[1], yb), m.p(ai[0], ai[1], ya)],
               k if k_dentro is None or rnd.random() > 0.3 else k_dentro)


def costilla(g, m, perfil, z, r, k, desde=0, hasta=None):
    n = len(perfil)
    hasta = n if hasta is None else hasta
    for j in range(desde, hasta):
        a, b = perfil[j % n], perfil[(j + 1) % n]
        tubo(g, m, (a[0] * 0.93, a[1] * 0.93, z), (b[0] * 0.93, b[1] * 0.93, z), r, k, lados=4)


def solido(g, x0, x1, y0, y1, z0, z1):
    g.solido(x0, x1, y0, y1, z0, z1)


def fin(g, nombre, huella, alto, bisel=BISEL):
    return g.objeto(nombre, huella, alto, bisel=bisel)


# ============================================================ SILO DE EXTRACCION (outpost)

def _silo_cuerpo(g, m, rnd, r, h, roto=0.0, faltan=(), techo=True):
    """Silo de chapa ondulada: virolas, cinchas, escalera de gato y techo conico."""
    n = 18
    perfil = [(math.cos(math.tau * i / n) * r, math.sin(math.tau * i / n) * r) for i in range(n)]
    mx = m.hijo(R=rot(pitch=-90))     # el eje del tramo (Z) pasa a ser la vertical
    virola = 2.4
    y = 0.0
    while y < h - 0.01:
        y1 = min(h, y + virola)
        ultimo = y1 >= h - 0.01
        casco_tramo(g, mx, perfil, y, y1, 0.14, rnd.choice(("chapa", "oxido_claro", "chapa")), rnd,
                    faltan=faltan if y > 1.0 else (), roto1=roto if ultimo else 0.0)
        y = y1
    for yb in [0.5 + i * virola for i in range(int(h / virola) + 1)]:
        if yb < h - 0.6:
            for j in range(n):
                if j in faltan and yb > 1.0:
                    continue
                a, b = perfil[j], perfil[(j + 1) % n]
                tubo(g, m, (a[0] * 1.03, yb, a[1] * 1.03), (b[0] * 1.03, yb, b[1] * 1.03), 0.06, "oxido_osc", lados=4)
    # escalera de gato con aros
    xs = r + 0.35
    for lado in (-0.25, 0.25):
        tubo(g, m, (lado, 0.6, -xs), (lado, h - 0.2 - roto, -xs), 0.03, "oxido_osc", lados=4)
    yy = 0.9
    while yy < h - roto - 0.4:
        tubo(g, m, (-0.25, yy, -xs), (0.25, yy, -xs), 0.02, "oxido_osc", lados=4)
        yy += 0.4
    yy = 2.6
    while yy < h - roto - 0.8:
        for j in range(6):
            a0, a1 = math.pi * j / 6, math.pi * (j + 1) / 6
            tubo(g, m, (math.cos(a0) * 0.42, yy, -xs - math.sin(a0) * 0.42),
                 (math.cos(a1) * 0.42, yy, -xs - math.sin(a1) * 0.42), 0.02, "oxido_osc", lados=3)
        yy += 1.3
    if techo:
        cil(g, m, 0, h, 0, r * 1.04, 0.5, r * 0.45, "oxido_claro", lados=n)
        cil(g, m, 0, h + r * 0.45, 0, 0.5, 0.35, 0.5, "chapa", lados=8)
        for j in range(0, n, 3):
            a = math.tau * j / n
            tubo(g, m, (math.cos(a) * r * 1.02, h + 0.05, math.sin(a) * r * 1.02),
                 (math.cos(a) * 0.5, h + r * 0.45, math.sin(a) * 0.5), 0.04, "oxido_osc", lados=4)


def _zocalo_silo(g, m, r):
    cil(g, m, 0, -1.6, 0, r + 0.8, r + 0.7, 2.0, "hormigon_viejo", lados=16)
    for j in range(8):
        a = math.tau * j / 8 + 0.2
        caja(g, m.hijo((math.cos(a) * (r + 0.55), 0, math.sin(a) * (r + 0.55)), rot(yaw=-math.degrees(a))),
             -0.25, 0.25, 0.3, 1.1, -0.25, 0.25, "oxido_osc")


def ru_silo_a():
    g = G(1001)
    m = M()
    rnd = random.Random(1001)
    r, h = 3.6, 14.0
    _zocalo_silo(g, m, r)
    _silo_cuerpo(g, m, rnd, r, h)
    # boca de descarga y tolva de salida, con su tubo al suelo
    tubo(g, m, (r * 0.7, 3.0, 0.0), (r + 2.2, 0.9, 0.0), 0.35, "oxido_claro", lados=8)
    caja(g, m, r + 1.8, r + 2.8, 0.0, 0.9, -0.6, 0.6, "hormigon_mancha")
    solido(g, -r, r, 0, h, -r, r)
    return fin(g, "ru_silo_a", (2 * r + 3.0, 2 * r + 1.8), h + r * 0.45 + 0.5)


def ru_silo_b():
    """Silo reventado: medio cuerpo con la boca mordida y el techo conico tirado al lado."""
    g = G(1002)
    m = M()
    rnd = random.Random(1002)
    r, h = 3.6, 7.5
    _zocalo_silo(g, m, r)
    _silo_cuerpo(g, m, rnd, r, h, roto=2.6, faltan={2, 3, 4}, techo=False)
    # el techo, caido y volcado
    mt = m.hijo((r + 3.6, 1.7, 1.5), rot(yaw=30, roll=104))
    cil(g, mt, 0, 0, 0, r * 1.04, 0.5, r * 0.45, "oxido_claro", lados=18)
    # chapas sueltas y cereal podrido (tierra) saliendo por el boquete
    for i in range(5):
        mc = m.hijo((rnd.uniform(-2, 4), 0.06, -r - rnd.uniform(0.8, 3.0)), rot(yaw=rnd.uniform(0, 360), roll=rnd.uniform(-6, 6)))
        poli(g, mc.hijo(R=rot(pitch=90)), dentado(rnd, rnd.uniform(1.0, 2.2), rnd.uniform(0.8, 1.6)), 0.05, rnd.choice(OXIDOS))
    for i in range(6):
        roca(g, m, rnd.uniform(-1.5, 1.5) + 1.0, 0.2, -r - rnd.uniform(0.2, 2.0), 1.2, 0.5, 1.0, "tierra", 2000 + i, n=10)
    solido(g, -r, r, 0, h - 1.0, -r, r)
    solido(g, r + 2.0, r + 6.4, 0, 2.5, -0.6, 3.6)
    return fin(g, "ru_silo_b", (2 * r + 9.0, 2 * r + 5.0), h + 0.5)


def ru_silo_c():
    """Pareja de silos chicos unidos por una pasarela que se ha venido abajo."""
    g = G(1003)
    m = M()
    rnd = random.Random(1003)
    r, h = 2.2, 10.0
    for sx, hh, roto in ((-3.4, h, 0.0), (3.4, h - 3.0, 1.8)):
        ms = m.hijo((sx, 0, 0))
        _zocalo_silo(g, ms, r)
        _silo_cuerpo(g, ms, rnd, r, hh, roto=roto, techo=roto == 0.0, faltan={7, 8} if roto else ())
        solido(g, sx - r, sx + r, 0, hh, -r, r)
    # pasarela: entra en el de la izquierda y cuelga hasta el suelo
    mp = m.hijo((-1.2, h - 0.6, 0), rot(roll=-62))
    caja(g, mp, 0, 5.8, -0.08, 0.0, -0.55, 0.55, "chapa")
    for zz in (-0.55, 0.55):
        tubo(g, mp, (0, 0, zz), (5.8, 0, zz), 0.03, "oxido_osc", lados=4)
        tubo(g, mp, (0, 1.0, zz), (4.0, 1.0, zz), 0.03, "oxido_osc", lados=4)
        for xx in (0.0, 1.3, 2.6, 3.9):
            tubo(g, mp, (xx, 0, zz), (xx, 1.0, zz), 0.025, "oxido_osc", lados=4)
    escombro_monton(g, m, rnd, 1.6, 2.0, 1.6, n=6)
    return fin(g, "ru_silo_c", (2 * (3.4 + r) + 1.6, 2 * r + 4.0), h + 1.5)


def ru_torre_extraccion():
    """Torre de perforacion de celosia, ladeada, con la corona y el cable colgando."""
    g = G(1004)
    m = M()
    rnd = random.Random(1004)
    caja(g, m, -3.4, 3.4, -1.6, 0.6, -3.4, 3.4, "hormigon_viejo")
    caja(g, m, -3.6, 3.6, 0.6, 0.75, -3.6, 3.6, "chapa")
    hierros(g, m, rnd, -3.2, 3.2, 0.6, 3.4, n=5)
    mt = m.hijo((0, 0.75, 0), rot(roll=7, pitch=-3))
    H = 17.0
    b0, b1 = 2.6, 0.7
    pts0 = [(-b0, -b0), (b0, -b0), (b0, b0), (-b0, b0)]
    pts1 = [(-b1, -b1), (b1, -b1), (b1, b1), (-b1, b1)]
    for (x0, z0), (x1, z1) in zip(pts0, pts1):
        tubo(g, mt, (x0, 0, z0), (x1, H, z1), 0.13, "oxido_claro", lados=5)
    pasos = 7
    for i in range(pasos):
        t0, t1 = i / pasos, (i + 1) / pasos
        for j in range(4):
            a0 = [pts0[j][q] * (1 - t0) + pts1[j][q] * t0 for q in (0, 1)]
            a1 = [pts0[(j + 1) % 4][q] * (1 - t1) + pts1[(j + 1) % 4][q] * t1 for q in (0, 1)]
            c1 = [pts0[(j + 1) % 4][q] * (1 - t0) + pts1[(j + 1) % 4][q] * t0 for q in (0, 1)]
            if not (i == 3 and j == 1):     # una diagonal partida
                tubo(g, mt, (a0[0], H * t0, a0[1]), (a1[0], H * t1, a1[1]), 0.06, "oxido_osc", lados=4)
            tubo(g, mt, (a0[0], H * t0, a0[1]), (c1[0], H * t0, c1[1]), 0.06, "oxido_osc", lados=4)
    # plataforma de trabajo a media altura y la corona arriba
    yp = H * 0.45
    bp = b0 + (b1 - b0) * 0.45 + 0.6
    caja(g, mt, -bp, bp, yp, yp + 0.1, -bp, bp, "chapa")
    caja(g, mt, -1.1, 1.1, H, H + 0.9, -1.1, 1.1, "oxido_claro")
    cil(g, mt.hijo((0, H + 1.3, 0), rot(roll=90)), 0, -0.6, 0, 0.6, 0.6, 1.2, "oxido_osc", lados=10)
    tubo(g, mt, (0.3, H + 0.8, 0), (0.6, 2.5, 0.4), 0.03, "metal_osc", lados=4)
    cil(g, mt, 0.6, 1.0, 0.4, 0.25, 0.25, 1.5, "chapa_pintada", lados=8)   # el gancho, caido
    # cuarto de motores de chapa al pie
    caja(g, m, 2.4, 5.6, 0.0, 2.6, -1.4, 1.4, "chapa_verde")
    caja(g, m, 2.3, 5.7, 2.6, 2.8, -1.5, 1.5, "oxido_claro")
    caja(g, m, 2.39, 2.42, 0.2, 2.2, -0.6, 0.5, "hueco")
    solido(g, -3.6, 3.6, 0, 0.75, -3.6, 3.6)
    solido(g, 2.4, 5.6, 0, 2.8, -1.4, 1.4)
    for (x0, z0) in pts0:
        solido(g, x0 - 0.3, x0 + 0.3, 0.75, 6.0, z0 - 0.3, z0 + 0.3)
    return fin(g, "ru_torre_extraccion", (11.4, 7.2), H + 2.5)


def _muro_roto(g, m, rnd, x0, x1, h, e, k="hormigon_viejo", hueco=None, mordisco=0.55):
    """Muro de hormigon con la coronacion rota en sierra (alturas al azar en cada metro, unidas en
    rampa), algun tramo casi a ras, ferralla asomando y el cimiento enterrado. `hueco` = (xa, xb, alto)."""
    n = max(1, int(round((x1 - x0) / 1.0)))
    xs = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
    # la coronacion va dando tumbos (paseo al azar), no en dientes; de vez en cuando un tramo
    # se ha venido abajo casi a ras
    hs = []
    f = rnd.uniform(0, mordisco * 0.6)
    for i in range(n + 1):
        f = min(mordisco, max(0.0, f + rnd.uniform(-0.22, 0.22)))
        caida = rnd.random() < 0.08
        hs.append(h * (1.0 - (rnd.uniform(0.75, 0.9) if caida else f)))
    for i in range(n):
        xa, xb = xs[i], xs[i + 1]
        ha, hb = hs[i], hs[i + 1]
        kk = rnd.choice((k, k, "hormigon_mancha")) if min(ha, hb) > 1.0 else k
        z0, z1 = -e / 2, e / 2
        if hueco and hueco[0] < (xa + xb) / 2 < hueco[1]:
            if min(ha, hb) > hueco[2] + 0.25:
                g.hexa([m.p(xa, hueco[2], z1), m.p(xb, hueco[2], z1), m.p(xb, hueco[2], z0), m.p(xa, hueco[2], z0),
                        m.p(xa, ha, z1), m.p(xb, hb, z1), m.p(xb, hb, z0), m.p(xa, ha, z0)], kk)
            caja(g, m, xa, xb, -1.2, 0.02, z0, z1, k)
            continue
        g.hexa([m.p(xa, -1.2, z1), m.p(xb, -1.2, z1), m.p(xb, -1.2, z0), m.p(xa, -1.2, z0),
                m.p(xa, ha, z1), m.p(xb, hb, z1), m.p(xb, hb, z0), m.p(xa, ha, z0)], kk)
        if min(ha, hb) < h * 0.7 and rnd.random() < 0.45:
            hierros(g, m, rnd, xa, xb, min(ha, hb), 0.0, n=2, largo=0.8)
        # las manchas de humedad al pie
        if rnd.random() < 0.3:
            caja(g, m, xa + 0.05, xb - 0.05, 0.0, rnd.uniform(0.4, 1.0), z0 - 0.015, z1 + 0.015, "hormigon_mancha")


def ru_nave_a():
    """Nave de almacenaje: cuatro muros rotos, cerchas oxidadas y media cubierta caida dentro."""
    g = G(1005)
    m = M()
    rnd = random.Random(1005)
    L, W, H, e = 18.0, 10.0, 4.6, 0.35
    caja(g, m, -L / 2, L / 2, -0.4, 0.08, -W / 2, W / 2, "hormigon_roto")
    for (lado, largo, hueco) in ((0, L, (-2.0, 2.0, 3.6)), (2, L, None), (1, W, (-1.0, 1.0, 2.3)), (3, W, None)):
        g.push(0, 0, 0, lado)
        zw = (W if lado % 2 == 0 else L) / 2
        g.push(0, 0, -zw + e / 2, 0)
        _muro_roto(g, M(), rnd, -largo / 2, largo / 2, H, e, hueco=hueco, mordisco=0.6 if lado == 2 else 0.35)
        g.pop()
        g.pop()
    # cerchas: tres en pie, una caida en diagonal
    for i, x in enumerate((-6.0, -2.0, 2.0, 6.0)):
        if i == 2:
            mc = m.hijo((x, 0.4, 0), rot(roll=0, pitch=0, yaw=0) @ rot(roll=-38))
            celosia(g, mc, (0, 0, -W / 2 + 0.5), (0, 0, W / 2 - 0.5), 0.5, "oxido_claro", pasos=6)
            continue
        celosia(g, m, (x, H - 0.3, -W / 2 + 0.3), (x, H + 1.2, 0), 0.4, "oxido_claro", pasos=3)
        if i != 3:
            celosia(g, m, (x, H + 1.2, 0), (x, H - 0.3, W / 2 - 0.3), 0.4, "oxido_claro", pasos=3)
    # restos de cubierta: chapas onduladas en un faldon, otras caidas dentro
    for i in range(5):
        x = -8.0 + i * 2.0
        caja(g, m.hijo((x, H + 0.6, -W / 4), rot(pitch=-16)), -0.98, 0.98, -0.03, 0.03, -2.6, 2.6, rnd.choice(OXIDOS))
    for i in range(6):
        mc = m.hijo((rnd.uniform(-L / 2 + 2, L / 2 - 2), rnd.uniform(0.3, 1.4), rnd.uniform(-W / 2 + 1.5, W / 2 - 1.5)),
                    rot(yaw=rnd.uniform(0, 360), pitch=rnd.uniform(-25, 25), roll=rnd.uniform(-25, 25)))
        caja(g, mc, -1.0, 1.0, -0.03, 0.03, -1.5, 1.5, rnd.choice(OXIDOS))
    escombro_monton(g, m, rnd, 4.0, 2.0, 2.4, n=9)
    escombro_monton(g, m, rnd, -6.5, -2.5, 1.5, n=5)
    for (x0, x1, z0, z1) in ((-L / 2, L / 2, -W / 2, -W / 2 + e), (-L / 2, L / 2, W / 2 - e, W / 2),
                             (-L / 2, -L / 2 + e, -W / 2, W / 2), (L / 2 - e, L / 2, -W / 2, W / 2)):
        solido(g, x0, x1, 0, H * 0.7, z0, z1)
    return fin(g, "ru_nave_a", (L, W), H + 1.6)


def ru_nave_b():
    """Esquina de un taller: dos muros en L, la cubierta caida en rampa y un puente grua."""
    g = G(1006)
    m = M()
    rnd = random.Random(1006)
    L, W, H, e = 11.0, 8.0, 5.2, 0.35
    caja(g, m, -L / 2, L / 2, -0.4, 0.08, -W / 2, W / 2, "hormigon_roto")
    g.push(0, 0, W / 2 - e / 2, 0)
    _muro_roto(g, M(), rnd, -L / 2, L / 2, H, e, mordisco=0.3)
    g.pop()
    g.push(-L / 2 + e / 2, 0, 0, 1)
    _muro_roto(g, M(), rnd, -W / 2, W / 2, H, e, hueco=(-1.2, 1.2, 3.2), mordisco=0.3)
    g.pop()
    # pilares en la otra esquina, uno partido
    for (x, z, hh) in ((L / 2 - 0.3, -W / 2 + 0.3, H), (L / 2 - 0.3, W / 2 - 0.3, 2.1), (-L / 2 + 0.3, -W / 2 + 0.3, H * 0.8)):
        caja(g, m, x - 0.3, x + 0.3, -1.0, hh, z - 0.3, z + 0.3, "hormigon_viejo")
        solido(g, x - 0.3, x + 0.3, 0, hh, z - 0.3, z + 0.3)
    hierros(g, m, rnd, L / 2 - 0.5, L / 2 - 0.1, 2.1, W / 2 - 0.3, n=3)
    # la cubierta entera, partida y apoyada en rampa
    mr = m.hijo((0.5, 0.0, -0.5), rot(yaw=8, roll=-24))
    for i in range(6):
        caja(g, mr, -4.6, 4.6, 1.4 + i * 0.0, 1.47, -3.4 + i * 1.15, -3.4 + i * 1.15 + 1.1, rnd.choice(OXIDOS))
    tubo(g, mr, (-4.6, 1.3, -3.5), (4.6, 1.3, -3.5), 0.1, "oxido_osc", lados=4)
    tubo(g, mr, (-4.6, 1.3, 3.5), (4.6, 1.3, 3.5), 0.1, "oxido_osc", lados=4)
    # viga carril del puente grua con el polipasto colgando
    tubo(g, m, (-L / 2 + 0.4, H - 0.6, W / 2 - 0.7), (L / 2 - 0.3, H - 0.6, W / 2 - 0.7), 0.16, "chapa_pintada", lados=4)
    caja(g, m, 1.0, 1.8, H - 1.3, H - 0.8, W / 2 - 1.0, W / 2 - 0.4, "chapa_pintada")
    tubo(g, m, (1.4, H - 1.3, W / 2 - 0.7), (1.4, 0.6, W / 2 - 0.9), 0.02, "metal_osc", lados=4)
    escombro_monton(g, m, rnd, -2.5, 2.0, 1.8, n=7)
    solido(g, -L / 2, L / 2, 0, H * 0.7, W / 2 - e, W / 2)
    solido(g, -L / 2, -L / 2 + e, 0, H * 0.7, -W / 2, W / 2)
    solido(g, -4.0, 5.0, 0, 2.6, -3.5, 2.5)
    return fin(g, "ru_nave_b", (L, W), H + 0.4)


def ru_cinta():
    """Cinta transportadora en su galeria de celosia, con una pata rota: cuelga hasta el suelo."""
    g = G(1007)
    m = M()
    rnd = random.Random(1007)
    a = (0.0, 0.6, -9.5)
    b = (0.0, 8.0, 7.0)
    medio = (0.0, 4.6, 0.8)
    celosia(g, m, a, (0.0, 3.0, -1.5), 1.6, "oxido_claro", pasos=5, r=0.07)
    # el tramo alto, partido y caido en angulo
    celosia(g, m, (0.0, 3.6, -0.6), (0.0, 0.8, 8.5), 1.6, "oxido_claro", pasos=5, r=0.07)
    # banda de goma colgando entre los dos tramos
    tubo(g, m, (0.0, 3.0, -1.4), (0.0, 1.2, 0.8), 0.05, "goma", lados=4)
    caja(g, m.hijo((0, 1.5, -5.5), rot(pitch=-11)), -0.5, 0.5, 0.0, 0.03, -4.4, 4.4, "goma")
    # patas: una en pie, otra torcida
    for (z, h, inc) in ((-5.0, 1.6, 0.0), (4.0, 3.0, 25.0)):
        mp = m.hijo((0, 0, z), rot(roll=inc))
        for x in (-1.0, 1.0):
            tubo(g, mp, (x, 0, 0), (x * 0.8, h, 0), 0.1, "oxido_osc", lados=5)
        tubo(g, mp, (-1.0, h * 0.5, 0), (1.0, h * 0.5, 0), 0.05, "oxido_osc", lados=4)
        caja(g, m, -1.4, 1.4, -1.0, 0.2, z - 0.5, z + 0.5, "hormigon_viejo")
    # la tolva de carga al pie, aplastada
    caja(g, m.hijo((0, 0.0, -9.6), rot(roll=6)), -1.4, 1.4, 0.0, 1.4, -1.0, 1.0, "chapa_pintada")
    escombro_monton(g, m, rnd, 0.6, 9.0, 1.4, n=6, k=("tierra", "roca", "tierra_osc"))
    solido(g, -1.0, 1.0, 0.0, 3.0, -9.5, -1.0)
    solido(g, -1.0, 1.0, 0.0, 3.0, 0.0, 8.5)
    return fin(g, "ru_cinta", (3.2, 20.0), 5.0)


def ru_tolva():
    """Tolva de mineral sobre cuatro patas con riostras, una pata doblada; montón de mineral debajo."""
    g = G(1008)
    m = M()
    rnd = random.Random(1008)
    mt = m.hijo((0, 0, 0), rot(roll=4, pitch=3))
    for (x, z) in ((-2.0, -2.0), (2.0, -2.0), (2.0, 2.0), (-2.0, 2.0)):
        h = 5.0 if (x, z) != (2.0, 2.0) else 4.3
        tubo(g, mt, (x * 1.15, 0, z * 1.15), (x, h, z), 0.16, "oxido_claro", lados=5)
        caja(g, m, x * 1.15 - 0.5, x * 1.15 + 0.5, -1.2, 0.25, z * 1.15 - 0.5, z * 1.15 + 0.5, "hormigon_viejo")
    for (p, q) in (((-2.2, 1.6, -2.2), (2.2, 3.6, -2.2)), ((2.2, 1.6, -2.2), (-2.2, 3.6, -2.2)),
                   ((-2.2, 1.6, 2.2), (-2.2, 3.6, -2.2)), ((2.2, 1.6, 2.2), (2.2, 3.6, -2.2))):
        tubo(g, mt, p, q, 0.06, "oxido_osc", lados=4)
    # el cajon: troncopiramide invertida + caja recta encima
    g.hexa([mt.p(-0.6, 5.0, -0.6), mt.p(0.6, 5.0, -0.6), mt.p(0.6, 5.0, 0.6), mt.p(-0.6, 5.0, 0.6),
            mt.p(-2.4, 7.4, -2.4), mt.p(2.4, 7.4, -2.4), mt.p(2.4, 7.4, 2.4), mt.p(-2.4, 7.4, 2.4)], "oxido_claro")
    caja(g, mt, -2.4, 2.4, 7.4, 9.0, -2.4, 2.4, "chapa_pintada")
    caja(g, mt, -2.5, 2.5, 7.9, 8.15, -2.5, 2.5, "franja_aviso")
    caja(g, mt, -0.4, 0.4, 4.4, 5.0, -0.4, 0.4, "oxido_osc")
    for i in range(10):
        roca(g, m, rnd.uniform(-1.4, 1.4), 0.25, rnd.uniform(-1.4, 1.4), 1.2, 0.8, 1.2, rnd.choice(("roca", "tierra", "oxido_osc")),
             3000 + i, n=10)
    for (x, z) in ((-2.0, -2.0), (2.0, -2.0), (2.0, 2.0), (-2.0, 2.0)):
        solido(g, x * 1.15 - 0.4, x * 1.15 + 0.4, 0, 5.0, z * 1.15 - 0.4, z * 1.15 + 0.4)
    solido(g, -2.4, 2.4, 5.2, 9.0, -2.4, 2.4)
    return fin(g, "ru_tolva", (6.2, 6.2), 9.4)


def ru_deposito_caido():
    """Deposito cilindrico horizontal que se cayo de su cuna: abollado, con la escotilla abierta."""
    g = G(1009)
    m = M()
    rnd = random.Random(1009)
    md = m.hijo((0, 1.55, 0), rot(yaw=4, roll=7))
    n = 16
    perfil = [(math.cos(math.tau * i / n) * 1.8, math.sin(math.tau * i / n) * 1.8 * (0.82 if i in (3, 4, 5) else 1.0))
              for i in range(n)]
    casco_tramo(g, md, perfil, -4.2, 4.2, 0.12, "chapa_verde", rnd)
    for zz in (-4.2, 4.2):
        mz = md.hijo((0, 0, zz), rot(pitch=90 if zz > 0 else -90))
        cil(g, mz, 0, 0, 0, 1.8, 0.9, 0.7, "chapa_verde", lados=n)
    for zz in (-2.8, 0.0, 2.8):
        costilla(g, md, [(x * 1.1, y * 1.1) for (x, y) in perfil], zz, 0.06, "oxido_osc")
    caja(g, md, -0.5, 0.5, 1.75, 1.95, -0.5, 0.5, "chapa")
    caja(g, md.hijo((0.5, 1.95, 0), rot(roll=-70)), 0.0, 1.0, 0, 0.06, -0.5, 0.5, "oxido_claro")
    # la cuna, volcada al lado
    for zz in (-2.6, 2.6):
        mc = m.hijo((2.9, 0.0, zz), rot(roll=-80))
        caja(g, mc, -0.2, 0.2, 0, 1.4, -0.25, 0.25, "oxido_osc")
        caja(g, mc, -1.6, 1.6, 1.4, 1.65, -0.25, 0.25, "oxido_osc")
    caja(g, m, -1.0, 1.0, -0.8, 0.1, -3.4, 3.4, "hormigon_mancha")
    roca(g, m, -2.4, 0.1, 0.0, 1.6, 0.35, 4.0, "tierra_osc", 3101, n=12)
    solido(g, -1.8, 1.8, 0, 3.2, -4.6, 4.6)
    return fin(g, "ru_deposito_caido", (7.0, 10.0), 3.6)


def ru_tuberias():
    """Tendido de tuberias sobre caballetes: un tramo partido apunta al cielo."""
    g = G(1010)
    m = M()
    rnd = random.Random(1010)
    for z in (-6.0, -2.0, 2.0, 6.0):
        caja(g, m, -1.3, 1.3, -1.0, 0.2, z - 0.4, z + 0.4, "hormigon_viejo")
        for x in (-1.0, 1.0):
            tubo(g, m, (x, 0.2, z), (x, 1.6, z), 0.08, "oxido_osc", lados=4)
        tubo(g, m, (-1.2, 1.6, z), (1.2, 1.6, z), 0.08, "oxido_osc", lados=4)
    for x, r, kk in ((-0.6, 0.32, "chapa_pintada"), (0.25, 0.26, "oxido_claro"), (0.85, 0.18, "chapa")):
        tubo(g, m, (x, 1.6 + r, -8.0), (x, 1.6 + r, 0.4), r, kk, lados=10)
        # bridas
        for zz in (-6.5, -3.5, -0.5):
            tubo(g, m, (x, 1.6 + r, zz), (x, 1.6 + r, zz + 0.15), r * 1.25, "oxido_osc", lados=10)
    # tramo partido: el gordo se levanta, el fino cae al suelo
    tubo(g, m, (-0.6, 1.92, 0.4), (-0.6, 4.6, 5.0), 0.32, "chapa_pintada", lados=10)
    tubo(g, m, (0.25, 1.86, 0.4), (0.4, 0.3, 7.6), 0.26, "oxido_claro", lados=10)
    tubo(g, m, (0.85, 1.78, 0.4), (0.85, 1.78, 8.0), 0.18, "chapa", lados=10)
    caja(g, m, 0.4, 1.3, 0.0, 1.1, 6.8, 7.8, "oxido_osc")   # la valvula, caida
    cil(g, m, 0.85, 1.6, 4.0, 0.12, 0.12, 0.8, "oxido_osc", lados=6)
    cil(g, m, 0.85, 2.4, 4.0, 0.35, 0.35, 0.06, "rojo_desvaido", lados=10)
    solido(g, -1.3, 1.3, 0, 2.3, -8.0, 0.4)
    return fin(g, "ru_tuberias", (3.0, 16.6), 5.0)


def ru_muro_a():
    g = G(1011)
    rnd = random.Random(1011)
    _muro_roto(g, M(), rnd, -3.0, 3.0, 3.4, 0.4, mordisco=0.7)
    escombro_monton(g, M(), rnd, 0.0, -1.2, 1.4, n=6)
    solido(g, -3.0, 3.0, 0, 2.2, -0.2, 0.2)
    return fin(g, "ru_muro_a", (6.0, 3.0), 3.4)


def ru_muro_b():
    """Esquina de muro con un vano de ventana y el dintel colgando."""
    g = G(1012)
    rnd = random.Random(1012)
    m = M()
    _muro_roto(g, m, rnd, -2.5, 2.5, 3.2, 0.4, hueco=(-0.8, 0.8, 1.0), mordisco=0.4)
    g.push(-2.5 + 0.2, 0, 1.6, 1)
    _muro_roto(g, M(), rnd, -1.6, 1.6, 2.6, 0.4, mordisco=0.6)
    g.pop()
    caja(g, m.hijo((0.3, 2.3, 0), rot(roll=-14)), -1.0, 1.0, 0, 0.25, -0.22, 0.22, "hormigon_mancha")
    escombro_monton(g, m, rnd, 0.6, -1.0, 1.2, n=5)
    solido(g, -2.5, 2.5, 0, 2.2, -0.2, 0.2)
    solido(g, -2.7, -2.3, 0, 2.0, 0.0, 3.2)
    return fin(g, "ru_muro_b", (5.4, 4.4), 3.2)


def ru_muro_c():
    """Lienzo largo de muro, medio tumbado: una parte en pie y otra caida en losas."""
    g = G(1013)
    rnd = random.Random(1013)
    m = M()
    _muro_roto(g, m, rnd, -4.5, 0.5, 2.8, 0.4, mordisco=0.35)
    for i in range(4):
        mc = m.hijo((1.2 + i * 1.05, 0.2, -0.8 - rnd.uniform(0, 0.6)), rot(yaw=rnd.uniform(-12, 12), pitch=rnd.uniform(-90, -70)))
        caja(g, mc, -0.5, 0.5, 0, 2.4 * rnd.uniform(0.6, 1.0), -0.2, 0.2, "hormigon_viejo")
    hierros(g, m, rnd, 0.3, 0.6, 0.4, 0.0, n=3)
    solido(g, -4.5, 0.5, 0, 2.2, -0.2, 0.2)
    return fin(g, "ru_muro_c", (9.5, 4.0), 2.8)


# ============================================================ CARGUERO ESTRELLADO (wreck)

CASCO = perfil_super(4.6, 3.2, n=20, pot=3.2)


def _casco_detalle(g, m, rnd, z0, z1, k="casco_nave"):
    """Paneles, franjas de aviso y quemaduras sobre un tramo de casco."""
    for j in (2, 3, 7, 8, 12, 13, 17, 18):
        a, b = CASCO[j], CASCO[(j + 1) % len(CASCO)]
        u = rnd.uniform(z0 + 0.4, z1 - 1.6)
        ka = rnd.choice(("casco_quemado", "hollin", "casco_quemado", "franja_aviso" if j in (7, 12) else "casco_nave"))
        g.hexa([m.p(a[0] * 1.012, a[1] * 1.012, u), m.p(b[0] * 1.012, b[1] * 1.012, u),
                m.p(b[0] * 1.03, b[1] * 1.03, u), m.p(a[0] * 1.03, a[1] * 1.03, u),
                m.p(a[0] * 1.012, a[1] * 1.012, u + 1.2), m.p(b[0] * 1.012, b[1] * 1.012, u + 1.2),
                m.p(b[0] * 1.03, b[1] * 1.03, u + 1.2), m.p(a[0] * 1.03, a[1] * 1.03, u + 1.2)], ka)


def ru_proa():
    """La proa: morro afilado clavado en el suelo, cabina con los cristales rotos y el corte de atras mordido."""
    g = G(2001)
    m = M()
    rnd = random.Random(2001)
    mp = m.hijo((0, 1.6, 0), rot(pitch=12, roll=-9))
    # tramos que se estrechan hacia el morro (-Z)
    escalas = [(1.0, 0.0), (0.97, -2.0), (0.9, -4.0), (0.76, -6.0), (0.55, -7.6), (0.28, -8.8)]
    for (s0, z0), (s1, z1) in zip(escalas[:-1], escalas[1:]):
        n = len(CASCO)
        for j in range(n):
            a, b = CASCO[j], CASCO[(j + 1) % n]
            ka = "casco_nave" if rnd.random() > 0.25 else "casco_quemado"
            if j in (4, 5) and z1 <= -4.0 and z0 >= -7.6:
                ka = "cristal_roto"
            g.hexa([mp.p(a[0] * s0, a[1] * s0, z0), mp.p(b[0] * s0, b[1] * s0, z0),
                    mp.p(b[0] * s1, b[1] * s1, z1), mp.p(a[0] * s1, a[1] * s1, z1),
                    mp.p(a[0] * s0 * 0.96, a[1] * s0 * 0.96, z0), mp.p(b[0] * s0 * 0.96, b[1] * s0 * 0.96, z0),
                    mp.p(b[0] * s1 * 0.96, b[1] * s1 * 0.96, z1), mp.p(a[0] * s1 * 0.96, a[1] * s1 * 0.96, z1)], ka)
    cil(g, mp.hijo((0, 0, -8.8), rot(pitch=-90)), 0, 0, 0, 0.28 * 3.2, 0.2, 0.9, "casco_quemado", lados=12)
    # marcos de la cabina
    for z in (-4.0, -5.0, -6.0, -7.0):
        s = 1.0 - (-z - 2.0) * 0.07
        for j in (4, 5, 6):
            a = CASCO[j]
            tubo(g, mp, (a[0] * s * 1.01, a[1] * s * 1.01, z), (a[0] * s * 0.95, a[1] * s * 0.95, z - 1.0), 0.05, "casco_quemado", lados=4)
    # tramo de atras, partido, con costillas y la cubierta de dentro
    casco_tramo(g, mp, CASCO, 0.0, 4.5, 0.12, "casco_nave", rnd, faltan={14, 15, 16}, roto1=2.4, k_dentro="casco_quemado")
    for z in (0.8, 2.2, 3.6):
        costilla(g, mp, CASCO, z, 0.1, "chapa")
    caja(g, mp, -4.0, 4.0, -1.6, -1.45, -4.0, 4.0, "chapa")
    _casco_detalle(g, mp, rnd, -1.0, 4.5)
    # el morro abre un surco: tierra levantada delante y a los lados
    for i in range(9):
        roca(g, m, rnd.uniform(-4.5, 4.5), 0.2, -9.0 - rnd.uniform(0, 3.0), 1.6, 0.8, 1.4, rnd.choice(("tierra", "tierra_osc", "roca")),
             4000 + i, n=10)
    raiz(g, m, -4.0, 4.0, -9.0, 4.0)
    solido(g, -4.4, 4.4, 0, 4.6, -6.0, 4.5)
    solido(g, -3.0, 3.0, 0, 2.5, -9.0, -6.0)
    return fin(g, "ru_proa", (11.0, 17.0), 6.4)


def _tramo_casco(nombre, semilla, largo, roll, faltan, pitch=0.0):
    g = G(semilla)
    m = M()
    rnd = random.Random(semilla)
    hundido = 1.3
    mc = m.hijo((0, 3.2 - hundido, 0), rot(roll=roll, pitch=pitch))
    casco_tramo(g, mc, CASCO, -largo / 2, largo / 2, 0.12, "casco_nave", rnd, faltan=faltan, roto0=1.8, roto1=1.8,
                k_dentro="casco_quemado")
    for i in range(int(largo / 1.4)):
        z = -largo / 2 + 0.9 + i * 1.4
        costilla(g, mc, CASCO, z, 0.1, "chapa")
    # cubierta interior y mamparo con su puerta
    caja(g, mc, -4.1, 4.1, -1.2, -1.05, -largo / 2 + 1.0, largo / 2 - 1.0, "chapa")
    caja(g, mc, -3.6, -0.7, -1.05, 2.2, -0.1, 0.1, "casco_quemado")
    caja(g, mc, 0.7, 3.6, -1.05, 2.2, -0.1, 0.1, "casco_quemado")
    # tuberias y cables colgando del techo
    for x in (-2.0, -1.4, 1.8):
        tubo(g, mc, (x, 2.7, -largo / 2 + 0.6), (x, 2.7, largo / 2 - 0.6), 0.08, rnd.choice(("chapa", "rojo_desvaido")), lados=6)
    for i in range(4):
        x = rnd.uniform(-2.5, 2.5)
        z = rnd.uniform(-largo / 2 + 1, largo / 2 - 1)
        tubo(g, mc, (x, 2.8, z), (x + rnd.uniform(-0.6, 0.6), rnd.uniform(-0.5, 1.5), z + rnd.uniform(-0.8, 0.8)), 0.03,
             "goma", lados=4)
    _casco_detalle(g, mc, rnd, -largo / 2, largo / 2)
    raiz(g, m, -4.2, 4.2, -largo / 2, largo / 2)
    # chapas arrancadas alrededor
    for i in range(5):
        mpl = m.hijo((rnd.uniform(-6, 6), 0.05, rnd.uniform(-largo / 2 - 1.5, largo / 2 + 1.5)),
                     rot(yaw=rnd.uniform(0, 360), pitch=90 + rnd.uniform(-8, 8)))
        poli(g, mpl, dentado(rnd, rnd.uniform(1.0, 2.0), rnd.uniform(0.8, 1.6), mordisco=0.5), 0.06,
             rnd.choice(("casco_nave", "casco_quemado")))
    solido(g, -4.5, 4.5, 0, 4.6, -largo / 2, largo / 2)
    return fin(g, nombre, (9.6, largo + 2.0), 6.0)


def ru_casco_a():
    return _tramo_casco("ru_casco_a", 2002, 10.0, 24.0, {15, 16})


def ru_casco_b():
    return _tramo_casco("ru_casco_b", 2003, 6.5, 92.0, {3, 4, 5, 6})


def ru_casco_c():
    return _tramo_casco("ru_casco_c", 2004, 8.0, -12.0, {8, 9, 10, 11, 12, 13}, pitch=-4.0)


def ru_costillas():
    """El esqueleto: la quilla medio enterrada y las cuadernas asomando como costillas."""
    g = G(2005)
    m = M()
    rnd = random.Random(2005)
    tubo(g, m, (0, -0.2, -7.5), (0, 0.4, 7.5), 0.45, "oxido_osc", lados=6)
    caja(g, m, -0.25, 0.25, 0.3, 1.0, -7.0, 7.0, "chapa")
    for i in range(10):
        z = -6.6 + i * 1.45
        n = len(CASCO)
        hasta = rnd.randint(4, 9)
        for lado in (1, -1):
            if rnd.random() < 0.2:
                continue
            h2 = hasta if lado == 1 else rnd.randint(3, 9)
            for j in range(15, 15 + h2):
                a, b = CASCO[j % n], CASCO[(j + 1) % n]
                pa = (a[0] * lado * 0.95, a[1] + 3.0 - 0.8, z)
                pb = (b[0] * lado * 0.95, b[1] + 3.0 - 0.8, z)
                if pa[1] < -0.5 and pb[1] < -0.5:
                    continue
                tubo(g, m, pa, pb, 0.12, "oxido_claro" if j % 2 else "oxido_osc", lados=4)
    for i in range(6):
        mpl = m.hijo((rnd.uniform(-5, 5), 0.05, rnd.uniform(-7, 7)), rot(yaw=rnd.uniform(0, 360), pitch=90))
        poli(g, mpl, dentado(rnd, rnd.uniform(1.0, 2.4), rnd.uniform(0.8, 1.8), mordisco=0.5), 0.06, rnd.choice(OXIDOS))
    escombro_monton(g, m, rnd, 0, 0, 5.0, n=8, k=("tierra", "tierra_osc", "ceniza"))
    solido(g, -0.5, 0.5, 0, 1.0, -7.5, 7.5)
    return fin(g, "ru_costillas", (10.0, 15.6), 5.8)


def ru_motor():
    """Gondola de un motor arrancada: tobera quemada, alabes a la vista y la toma de aire aplastada."""
    g = G(2006)
    m = M()
    rnd = random.Random(2006)
    me = m.hijo((0, 1.7, 0), rot(yaw=0, pitch=-6, roll=14))
    mz = me.hijo(R=rot(pitch=90))      # eje del motor = Z del marco
    cil(g, mz, 0, -4.0, 0, 2.0, 2.2, 6.0, "casco_nave", lados=16)
    cil(g, mz, 0, 2.0, 0, 2.2, 2.6, 2.6, "casco_quemado", lados=16)     # tobera
    cil(g, mz, 0, 2.0, 0, 1.4, 2.2, 2.62, "hollin", lados=16)
    cil(g, mz, 0, -4.4, 0, 1.6, 2.0, 0.4, "chapa", lados=16)
    # alabes en la boca
    for j in range(10):
        a = math.tau * j / 10
        tubo(g, mz, (0, -4.3, 0), (math.cos(a) * 1.5, -4.2, math.sin(a) * 1.5), 0.08, "chapa", lados=3)
    cil(g, mz, 0, -4.5, 0, 0.45, 0.2, 0.6, "metal_osc", lados=8)
    # costados quemados, franja y la riostra arrancada
    for j in range(6):
        a = math.tau * j / 6 + 0.3
        caja(g, mz.hijo((math.cos(a) * 2.05, -1.0, math.sin(a) * 2.05), rot(yaw=-math.degrees(a))), -0.05, 0.05,
             -1.2, 1.2, -0.6, 0.6, rnd.choice(("casco_quemado", "hollin", "franja_aviso")))
    tubo(g, me, (0, 2.1, 0), (0.6, 4.6, -1.0), 0.3, "oxido_osc", lados=6)
    caja(g, me.hijo((0.6, 4.6, -1.0), rot(roll=30)), -0.8, 0.8, -0.2, 0.2, -0.7, 0.7, "casco_quemado")
    roca(g, m, 0.0, 0.0, 5.0, 3.0, 0.6, 1.4, "ceniza", 5001, n=12)
    raiz(g, m, -2.0, 2.0, -4.0, 4.0)
    solido(g, -2.2, 2.2, 0, 3.8, -4.5, 4.5)
    return fin(g, "ru_motor", (5.6, 11.0), 5.2)


def ru_ala():
    """Trozo de ala clavado en el suelo, con el flap colgando y la luz de posicion rota."""
    g = G(2007)
    m = M()
    rnd = random.Random(2007)
    ma = m.hijo((0, -0.6, 0), rot(yaw=0, roll=52))
    perfil = [(0, 0), (9.0, 1.2), (9.0, 3.2), (0, 5.4)]
    poli(g, ma.hijo(R=rot(pitch=90)), perfil, 0.45, "casco_nave")
    poli(g, ma.hijo((0, 0.24, 0), rot(pitch=90)), [(0.5, 0.6), (8.5, 1.4), (8.5, 2.0), (0.5, 1.6)], 0.05, "franja_aviso")
    poli(g, ma.hijo((0, 0.24, 0), rot(pitch=90)), [(3.0, 2.5), (6.0, 2.6), (6.4, 4.2), (2.4, 4.4)], 0.05, "casco_quemado")
    mf = ma.hijo((4.0, 0, 5.4), rot(yaw=0) @ rot(pitch=40))
    caja(g, mf, -3.6, 3.6, -0.1, 0.1, 0.0, 1.1, "casco_nave")
    cil(g, ma, 9.0, -0.25, 2.2, 0.2, 0.2, 0.5, "cristal_roto", lados=8)
    for i in range(3):
        tubo(g, ma, (rnd.uniform(0.2, 0.6), 0.0, 1.0 + i * 1.3), (rnd.uniform(-1.2, -0.4), rnd.uniform(-0.4, 0.4), 1.2 + i * 1.3),
             0.05, rnd.choice(("goma", "rojo_desvaido")), lados=4)
    for i in range(5):
        roca(g, m, rnd.uniform(-1.5, 1.5), 0.15, rnd.uniform(-0.5, 5.5), 1.0, 0.45, 0.9, "tierra", 5100 + i, n=10)
    solido(g, -0.3, 6.0, 0, 6.5, 0.0, 5.4)
    return fin(g, "ru_ala", (7.0, 6.4), 7.5)


def ru_aleta():
    """Estabilizador de cola, de pie como una lapida, con el numero de matricula medio borrado."""
    g = G(2008)
    m = M()
    rnd = random.Random(2008)
    ma = m.hijo((0, -0.8, 0), rot(roll=-8))
    poli(g, ma, [(-2.6, 0), (2.6, 0), (1.2, 6.6), (-0.6, 6.8), (-2.2, 2.0)], 0.4, "casco_nave")
    poli(g, ma.hijo((0, 0, -0.21)), [(-1.6, 2.0), (1.4, 2.0), (1.1, 3.0), (-1.5, 3.0)], 0.03, "rojo_desvaido")
    poli(g, ma.hijo((0, 0, -0.21)), [(-1.0, 4.0), (0.4, 3.8), (0.8, 5.4), (-0.6, 5.8)], 0.03, "casco_quemado")
    cil(g, ma, 0.3, 6.6, 0, 0.18, 0.12, 0.5, "cristal_roto", lados=8)
    caja(g, m, -3.0, 3.0, -1.4, 0.1, -0.9, 0.9, "tierra_osc")
    for i in range(4):
        roca(g, m, rnd.uniform(-2.5, 2.5), 0.15, rnd.uniform(-1.4, 1.4), 0.9, 0.5, 0.9, "tierra", 5200 + i, n=10)
    solido(g, -2.6, 2.6, 0, 5.0, -0.3, 0.3)
    return fin(g, "ru_aleta", (6.0, 2.4), 6.2)


def _contenedor(g, m, rnd, k, abierto=True):
    """Contenedor de 6 x 2,4 x 2,6 de chapa ondulada (costillas), con o sin puertas."""
    L, W, H = 6.0, 2.4, 2.6
    caja(g, m, -L / 2, L / 2, 0, 0.15, -W / 2, W / 2, "oxido_osc")
    caja(g, m, -L / 2, L / 2, H - 0.1, H, -W / 2, W / 2, k)
    for z in (-W / 2, W / 2):
        caja(g, m, -L / 2, L / 2, 0.15, H - 0.1, z - 0.04 if z > 0 else z, z if z > 0 else z + 0.04, k)
        for i in range(13):
            x = -L / 2 + 0.25 + i * 0.46
            caja(g, m, x - 0.06, x + 0.06, 0.15, H - 0.1, z - 0.07 if z < 0 else z, z if z < 0 else z + 0.07, k)
    caja(g, m, L / 2 - 0.05, L / 2, 0.15, H - 0.1, -W / 2, W / 2, k)
    for x in (-L / 2, L / 2):
        for z in (-W / 2, W / 2):
            caja(g, m, x - 0.1 if x > 0 else x, x if x > 0 else x + 0.1, 0, H, z - 0.1 if z > 0 else z, z if z > 0 else z + 0.1, "oxido_osc")
    if abierto:
        for z, ang in ((-W / 2, -110), (W / 2, 75)):
            md = m.hijo((-L / 2, 0.15, z), rot(yaw=ang))
            caja(g, md, 0, W / 2, 0, H - 0.3, -0.03, 0.03, k)
    else:
        caja(g, m, -L / 2, -L / 2 + 0.05, 0.15, H - 0.1, -W / 2, W / 2, k)


def ru_contenedor_a():
    """Contenedor reventado: puertas abiertas y la carga desparramada."""
    g = G(2009)
    m = M()
    rnd = random.Random(2009)
    _contenedor(g, m.hijo((0.5, 0, 0), rot(roll=5)), rnd, "chapa_pintada")
    for i in range(7):
        x = -4.0 - rnd.uniform(0, 3.0)
        z = rnd.uniform(-2.0, 2.0)
        mc = m.hijo((x, 0, z), rot(yaw=rnd.uniform(0, 90), roll=rnd.uniform(-20, 20)))
        l = rnd.uniform(0.6, 1.1)
        caja(g, mc, -l / 2, l / 2, 0, l * 0.8, -l / 2, l / 2, rnd.choice(("madera_clara", "madera", "chapa_verde", "blanco_sucio")))
    for i in range(3):
        cil(g, m.hijo((rnd.uniform(-6, -3), 0.35, rnd.uniform(-2, 2)), rot(yaw=rnd.uniform(0, 180), roll=90)), 0, -0.45, 0,
            0.32, 0.32, 0.9, rnd.choice(("rojo_desvaido", "oxido_claro")), lados=10)
    solido(g, -2.5, 3.5, 0, 2.6, -1.2, 1.2)
    return fin(g, "ru_contenedor_a", (11.0, 5.0), 2.8)


def ru_contenedor_b():
    """Contenedor volcado de costado y abollado, medio enterrado."""
    g = G(2010)
    m = M()
    rnd = random.Random(2010)
    _contenedor(g, m.hijo((0, 1.2, -1.3), rot(yaw=12) @ rot(pitch=88)), rnd, "chapa_verde", abierto=False)
    roca(g, m, 0.0, 0.0, 1.6, 3.4, 0.6, 1.0, "tierra", 5300, n=12)
    solido(g, -3.0, 3.0, 0, 2.4, -1.4, 1.4)
    return fin(g, "ru_contenedor_b", (6.6, 4.0), 2.6)


def ru_placas():
    """Chapas del casco arrancadas, desparramadas por el suelo (no estorban: sin colision)."""
    g = G(2011)
    m = M()
    rnd = random.Random(2011)
    for i in range(11):
        mpl = m.hijo((rnd.uniform(-4, 4), 0.05 + i * 0.012, rnd.uniform(-4, 4)),
                     rot(yaw=rnd.uniform(0, 360), pitch=90 + rnd.uniform(-10, 10), roll=rnd.uniform(-8, 8)))
        poli(g, mpl, dentado(rnd, rnd.uniform(0.8, 2.4), rnd.uniform(0.6, 1.8), mordisco=0.6), 0.06,
             rnd.choice(("casco_nave", "casco_quemado", "casco_nave", "hollin")))
    for i in range(3):
        mpl = m.hijo((rnd.uniform(-3, 3), 0.0, rnd.uniform(-3, 3)), rot(yaw=rnd.uniform(0, 360), pitch=rnd.uniform(40, 70)))
        poli(g, mpl, dentado(rnd, rnd.uniform(1.0, 1.8), rnd.uniform(1.0, 1.6), mordisco=0.5), 0.06, "casco_nave")
    return fin(g, "ru_placas", (8.0, 8.0), 1.6)


def ru_surco():
    """El surco del aterrizaje: dos cordones de tierra removida y piedras, y tierra chamuscada en medio."""
    g = G(2012)
    m = M()
    rnd = random.Random(2012)
    for lado in (-1, 1):
        for i in range(9):
            z = -9.0 + i * 2.2
            roca(g, m, lado * (2.6 + rnd.uniform(-0.3, 0.3)), 0.15, z, 1.6, 0.6 + 0.5 * (1 - abs(z) / 10), 1.6,
                 rnd.choice(("tierra", "tierra_osc", "tierra")), 5400 + i * 2 + (lado > 0), n=12)
    caja(g, m, -2.0, 2.0, -0.4, 0.03, -10.0, 10.0, "ceniza")
    for i in range(6):
        roca(g, m, rnd.uniform(-2, 2), 0.1, rnd.uniform(-9, 9), 0.5, 0.35, 0.5, "roca", 5500 + i, n=8)
    return fin(g, "ru_surco", (7.0, 20.0), 1.2)


# ============================================================ ESTACION METEOROLOGICA (station_ruin)

def _mastil(g, m, H, rnd, k="blanco_sucio", r=0.07):
    """Mastil triangular de celosia de 0,6 m de lado hasta H, con franjas rojas y blancas."""
    b = 0.35
    esq = [(b, 0.0), (-b / 2, b * 0.87), (-b / 2, -b * 0.87)]
    tramo = 2.0
    y = 0.0
    i = 0
    while y < H - 0.01:
        y1 = min(H, y + tramo)
        kk = "rojo_desvaido" if i % 2 else k
        for (x, z) in esq:
            tubo(g, m, (x, y, z), (x, y1, z), r, kk, lados=4)
        for j in range(3):
            x0, z0 = esq[j]
            x1, z1 = esq[(j + 1) % 3]
            tubo(g, m, (x0, y, z0), (x1, y1, z1), r * 0.5, kk, lados=3)
            tubo(g, m, (x0, y1, z0), (x1, y1, z1), r * 0.5, kk, lados=3)
        y = y1
        i += 1


def _instrumentos(g, m, y, rnd):
    """Lo de la punta: anemometro de cazoletas, veleta, pluviometro y brazo con sensores."""
    tubo(g, m, (0, y, 0), (0, y + 1.2, 0), 0.05, "metal", lados=6)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (0, y + 1.2, 0), (math.cos(a) * 0.5, y + 1.2, math.sin(a) * 0.5), 0.02, "metal", lados=4)
        g.esfera(*m.p(math.cos(a) * 0.5, y + 1.2, math.sin(a) * 0.5), 0.12, "blanco_sucio", lados=8, anillos=4)
    tubo(g, m, (-1.4, y + 0.5, 0), (1.4, y + 0.5, 0), 0.04, "metal", lados=4)
    caja(g, m, 1.3, 1.6, y + 0.3, 0.0 + y + 0.75, -0.15, 0.15, "blanco_sucio")
    cil(g, m, -1.4, y + 0.5, 0, 0.12, 0.12, 0.45, "blanco_sucio", lados=8)
    caja(g, m, -0.2, 0.2, y + 1.5, y + 1.55, -0.05, 0.7, "chapa")


def ru_mastil_caido():
    """El mastil grande, tumbado entero en el suelo, con los instrumentos de la punta destrozados."""
    g = G(3001)
    m = M()
    rnd = random.Random(3001)
    caja(g, m, -1.2, 1.2, -1.6, 0.4, 10.8, 13.2, "hormigon_viejo")
    hierros(g, m, rnd, -0.8, 0.8, 0.4, 12.0, n=4)
    mm = m.hijo((0, 0.5, 12.0), rot(pitch=-90) @ rot(yaw=0, pitch=0, roll=3))
    _mastil(g, mm, 22.0, rnd)
    _instrumentos(g, mm, 22.0, rnd)
    # vientos sueltos en el suelo
    for (x, z) in ((-6.0, 6.0), (6.0, 4.0), (-3.0, -10.0)):
        tubo(g, m, (0, 0.6, 12.0 - 8.0), (x, 0.03, z), 0.02, "metal_osc", lados=3)
        caja(g, m, x - 0.4, x + 0.4, -0.6, 0.25, z - 0.4, z + 0.4, "hormigon_viejo")
    solido(g, -0.5, 0.5, 0, 1.2, -10.0, 12.0)
    return fin(g, "ru_mastil_caido", (4.0, 25.0), 2.0)


def ru_mastil_roto():
    """El arranque del mastil, de pie: 8 m y la punta doblada colgando, con su baliza aun viva."""
    g = G(3002)
    m = M()
    rnd = random.Random(3002)
    caja(g, m, -1.2, 1.2, -1.6, 0.4, -1.2, 1.2, "hormigon_viejo")
    _mastil(g, m.hijo((0, 0.4, 0)), 8.0, rnd)
    mt = m.hijo((0, 8.4, 0), rot(roll=-118))
    _mastil(g, mt, 4.5, rnd)
    cil(g, mt, 0, 4.5, 0, 0.18, 0.18, 0.3, "baliza_roja", lados=8)
    g.ancla("baliza", *mt.p(0, 4.65, 0))
    for (x, z) in ((-5.0, 3.0), (4.5, 3.5), (0.5, -5.5)):
        tubo(g, m, (0, 7.6, 0), (x, 0.05, z), 0.02, "metal_osc", lados=3)
        caja(g, m, x - 0.4, x + 0.4, -0.6, 0.25, z - 0.4, z + 0.4, "hormigon_viejo")
    solido(g, -1.2, 1.2, 0, 8.4, -1.2, 1.2)
    return fin(g, "ru_mastil_roto", (2.4, 2.4), 10.0)


def ru_radomo():
    """Radomo: esfera de paneles sobre una base de hormigon, con un boquete que deja ver la antena."""
    g = G(3003)
    m = M()
    rnd = random.Random(3003)
    cil(g, m, 0, -1.6, 0, 3.4, 3.2, 3.4, "hormigon_viejo", lados=12)
    caja(g, m, -0.7, 0.7, 0.2, 1.6, -3.3, -3.0, "hueco")
    R = 3.4
    c = (0, 1.8 + R * 0.75, 0)
    lados, anillos = 14, 9
    for i in range(1, anillos):
        f0, f1 = math.pi * (i - 1) / anillos, math.pi * i / anillos
        if f0 > math.pi * 0.78:
            continue
        for kq in range(lados):
            if (i in (3, 4, 5) and kq in (2, 3, 4)) or (i == 2 and kq == 3) or rnd.random() < 0.05:
                continue
            a0, a1 = math.tau * kq / lados, math.tau * (kq + 1) / lados
            pts = []
            for (f, a) in ((f0, a0), (f0, a1), (f1, a1), (f1, a0)):
                pts.append((c[0] + math.sin(f) * math.cos(a) * R, c[1] + math.cos(f) * R, c[2] + math.sin(f) * math.sin(a) * R))
            ins = [(c[0] + (p[0] - c[0]) * 0.97, c[1] + (p[1] - c[1]) * 0.97, c[2] + (p[2] - c[2]) * 0.97) for p in pts]
            g.hexa([m.p(*q) for q in pts] + [m.p(*q) for q in ins], "blanco_sucio" if rnd.random() > 0.15 else "chapa")
    # la antena de dentro, torcida
    tubo(g, m, (0, 1.8, 0), (0, 3.6, 0), 0.25, "metal_osc", lados=8)
    plato(g, (0, 4.2, 0), (0.3, 0.6, -0.75), 2.0, 0.5, "chapa")
    # paneles caidos al pie
    for i in range(5):
        mpl = m.hijo((rnd.uniform(-1.5, 2.5), 1.9 + 0.02 * i, -2.8 - rnd.uniform(0, 1.2)) if i < 3 else
                     (rnd.uniform(-2, 2), 0.05, -4.0 - rnd.uniform(0, 1.5)),
                     rot(yaw=rnd.uniform(0, 360), pitch=90 + rnd.uniform(-15, 15)))
        poli(g, mpl, [(-0.7, -0.6), (0.7, -0.6), (0.8, 0.5), (0.0, 0.8), (-0.8, 0.5)], 0.05, "blanco_sucio")
    solido(g, -3.3, 3.3, 0, 1.8, -3.3, 3.3)
    solido(g, -2.6, 2.6, 1.8, 6.0, -2.6, 2.6)
    return fin(g, "ru_radomo", (7.0, 8.0), 1.8 + R * 1.75)


def ru_parabolica():
    """Antena parabolica grande arrancada de su pedestal: el plato boca abajo apoyado en el borde."""
    g = G(3004)
    m = M()
    rnd = random.Random(3004)
    cil(g, m, -2.4, -1.4, 0, 0.9, 0.8, 2.6, "hormigon_viejo", lados=10)
    tubo(g, m, (-2.4, 1.2, 0), (-2.0, 2.0, 0.3), 0.3, "chapa", lados=8)
    plato(g, (1.0, 1.8, 0.0), (0.8, -0.55, 0.2), 3.0, 0.8, "blanco_sucio")
    for j in range(4):
        a = math.tau * j / 4 + 0.4
        tubo(g, m, (1.0 + math.cos(a) * 2.4, 1.8 + 0.5 * math.sin(a), math.sin(a) * 2.4), (2.4, 0.6, 0.0), 0.04, "metal", lados=4)
    cil(g, m, 2.4, 0.0, 0.0, 0.3, 0.25, 0.7, "chapa", lados=8)
    hierros(g, m, rnd, -2.8, -2.0, 1.2, 0.0, n=3)
    solido(g, -3.3, -1.5, 0, 1.2, -0.9, 0.9)
    solido(g, -1.0, 3.2, 0, 3.4, -2.8, 2.8)
    return fin(g, "ru_parabolica", (7.6, 6.6), 4.2)


def _modulo(g, m, rnd, L=8.0, W=3.4, H=2.9, k="blanco_sucio", aplastado=False):
    """Modulo prefabricado: paredes de panel, ventanas rotas, puerta colgando y patas."""
    for x in (-L / 2 + 0.4, 0.0, L / 2 - 0.4):
        for z in (-W / 2 + 0.3, W / 2 - 0.3):
            caja(g, m, x - 0.12, x + 0.12, -0.6, 0.5, z - 0.12, z + 0.12, "oxido_osc")
    caja(g, m, -L / 2, L / 2, 0.5, 0.75, -W / 2, W / 2, "chapa")
    e = 0.12
    for z in (-W / 2, W / 2):
        x = -L / 2
        while x < L / 2 - 0.01:
            w = 1.0
            ventana = abs(x + 0.5) < L / 2 - 1.0 and int((x + L / 2)) % 2 == 1
            z0, z1 = (z, z + e) if z < 0 else (z - e, z)
            if ventana:
                caja(g, m, x, x + w, 0.75, 1.6, z0, z1, k)
                caja(g, m, x, x + w, 2.4, H, z0, z1, k)
                caja(g, m, x + 0.1, x + w - 0.1, 1.6, 2.4, (z0 + z1) / 2 - 0.01, (z0 + z1) / 2 + 0.01, "cristal_roto")
            else:
                caja(g, m, x, x + w, 0.75, H, z0, z1, k if rnd.random() > 0.15 else "chapa")
            x += w
    for x in (-L / 2, L / 2):
        x0, x1 = (x, x + e) if x < 0 else (x - e, x)
        if x < 0:
            caja(g, m, x0, x1, 0.75, H, -W / 2, -0.5, k)
            caja(g, m, x0, x1, 0.75, H, 0.5, W / 2, k)
            caja(g, m, x0, x1, 2.6, H, -0.5, 0.5, k)
            caja(g, m.hijo((x0, 0.8, -0.5), rot(yaw=-80, roll=12)), -0.04, 0.04, 0, 1.8, 0, 1.0, "chapa")
        else:
            caja(g, m, x0, x1, 0.75, H, -W / 2, W / 2, k)
    franja_y = 0.9
    caja(g, m, -L / 2 - 0.01, L / 2 + 0.01, franja_y, franja_y + 0.18, -W / 2 - 0.01, W / 2 + 0.01, "rojo_desvaido")
    if aplastado:
        for lado in (-1, 1):
            mt = m.hijo((0, H, lado * W / 4), rot(roll=0, pitch=lado * 14))
            caja(g, mt, -L / 2, L / 2, -0.55, -0.42, -W / 4, W / 4, "chapa")
    else:
        caja(g, m, -L / 2 - 0.1, L / 2 + 0.1, H, H + 0.15, -W / 2 - 0.1, W / 2 + 0.1, "chapa")
        caja(g, m, 1.0, 2.0, H + 0.15, H + 0.8, -0.6, 0.6, "chapa")    # equipo de clima
        caja(g, m, 2.4, 2.6, H + 0.15, H + 1.6, -0.1, 0.1, "metal_osc")
    # escalerilla de la puerta
    for i in range(3):
        caja(g, m, -L / 2 - 0.35 - i * 0.3, -L / 2 - 0.05 - i * 0.3, 0.6 - i * 0.2, 0.65 - i * 0.2, -0.55, 0.55, "chapa")


def ru_modulo_a():
    """Modulo de la estacion, hundido de un lado y escorado."""
    g = G(3005)
    m = M()
    rnd = random.Random(3005)
    _modulo(g, m.hijo((0, -0.1, 0), rot(roll=-7, pitch=3)), rnd)
    escombro_monton(g, m, rnd, 3.0, 2.4, 1.0, n=4)
    solido(g, -4.0, 4.0, 0, 3.0, -1.7, 1.7)
    return fin(g, "ru_modulo_a", (9.0, 4.6), 3.8)


def ru_modulo_b():
    """Modulo con el techo hundido en V, sin patas de un lado."""
    g = G(3006)
    m = M()
    rnd = random.Random(3006)
    _modulo(g, m.hijo((0, -0.5, 0), rot(pitch=-6)), rnd, L=6.0, k="chapa_verde", aplastado=True)
    for i in range(4):
        mpl = m.hijo((rnd.uniform(-3, 3), 0.05, 2.6 + rnd.uniform(0, 1.2)), rot(yaw=rnd.uniform(0, 360), pitch=90))
        poli(g, mpl, dentado(rnd, 1.0, 0.9), 0.05, "chapa_verde")
    solido(g, -3.0, 3.0, 0, 2.6, -1.7, 1.7)
    return fin(g, "ru_modulo_b", (7.0, 6.0), 3.0)


def ru_garita():
    """Garita de instrumentos: la caseta de lamas (abierta), el pluviometro y un panel solar roto."""
    g = G(3007)
    m = M()
    rnd = random.Random(3007)
    caja(g, m, -2.4, 2.4, -0.8, 0.12, -2.4, 2.4, "hormigon_roto")
    for (x, z) in ((-0.5, -0.4), (0.5, -0.4), (0.5, 0.4), (-0.5, 0.4)):
        tubo(g, m, (x, 0.1, z), (x, 1.2, z), 0.04, "blanco_sucio", lados=4)
    caja(g, m, -0.6, 0.6, 1.2, 2.0, -0.5, 0.5, "blanco_sucio")
    for i in range(5):
        y = 1.3 + i * 0.14
        caja(g, m, -0.61, 0.61, y, y + 0.05, -0.52, -0.5, "chapa")
    caja(g, m.hijo((-0.6, 1.2, -0.5), rot(yaw=-110)), 0, 1.2, 0, 0.8, -0.02, 0.02, "blanco_sucio")
    caja(g, m, -0.65, 0.65, 2.0, 2.1, -0.55, 0.55, "blanco_sucio")
    cil(g, m, 1.6, 0.1, 1.2, 0.15, 0.15, 1.0, "metal", lados=8)
    cil(g, m, 1.6, 1.1, 1.2, 0.22, 0.2, 0.4, "blanco_sucio", lados=10)
    # panel solar en su soporte, partido
    tubo(g, m, (-1.6, 0.1, 1.4), (-1.6, 1.5, 1.4), 0.05, "metal", lados=4)
    caja(g, m.hijo((-1.6, 1.5, 1.4), rot(pitch=-35)), -0.8, 0.8, 0, 0.05, -0.55, 0.55, "panel_solar")
    caja(g, m.hijo((-1.0, 0.1, -1.6), rot(yaw=25, pitch=-80)), -0.8, 0.8, 0, 0.05, -0.55, 0.55, "panel_solar")
    # anemometro de mastil corto, torcido
    tubo(g, m, (1.8, 0.1, -1.6), (2.2, 3.0, -1.4), 0.04, "metal", lados=4)
    _instrumentos(g, M(m.p(2.2, 0.0, -1.4), rot(roll=-8)), 2.9, rnd)
    solido(g, -0.6, 0.6, 0, 2.1, -0.5, 0.5)
    return fin(g, "ru_garita", (4.8, 4.8), 4.3)


def ru_paneles():
    """Campo de paneles solares: filas inclinadas, unos en su sitio, otros caidos o sin placa."""
    g = G(3008)
    m = M()
    rnd = random.Random(3008)
    for fila in range(2):
        z = -1.6 + fila * 3.2
        for i in range(4):
            x = -4.5 + i * 3.0
            for xx in (x - 1.1, x + 1.1):
                tubo(g, m, (xx, 0, z + 0.5), (xx, 1.3, z + 0.5), 0.05, "metal", lados=4)
                tubo(g, m, (xx, 0, z - 0.5), (xx, 0.7, z - 0.5), 0.05, "metal", lados=4)
            r = rnd.random()
            if r < 0.55:
                caja(g, m.hijo((x, 1.0, z), rot(pitch=-30)), -1.4, 1.4, 0, 0.05, -0.75, 0.75, "panel_solar")
                caja(g, m.hijo((x, 1.0, z), rot(pitch=-30)), -1.45, 1.45, -0.04, 0.0, -0.8, 0.8, "metal")
            elif r < 0.85:
                caja(g, m.hijo((x + rnd.uniform(-0.5, 0.5), 0.0, z - 1.0), rot(yaw=rnd.uniform(-30, 30), pitch=rnd.uniform(-10, -5))),
                     -1.4, 1.4, 0, 0.05, -0.75, 0.75, "panel_solar")
    caja(g, m, 5.6, 6.6, 0.0, 1.2, -0.6, 0.6, "chapa")   # el inversor
    for i in range(3):
        tubo(g, m, (5.6, 0.3, -0.2 + i * 0.2), (-5.0, 0.05, -0.2 + i * 0.3), 0.03, "goma", lados=3)
    solido(g, 5.6, 6.6, 0, 1.2, -0.6, 0.6)
    return fin(g, "ru_paneles", (13.4, 6.4), 1.8)


def ru_baliza():
    """Poste de emergencia con su caja de bateria: la luz roja aun parpadea."""
    g = G(3009)
    m = M()
    caja(g, m, -0.5, 0.5, -0.6, 0.2, -0.5, 0.5, "hormigon_viejo")
    tubo(g, m, (0, 0.2, 0), (0.1, 3.0, 0.05), 0.07, "franja_aviso", lados=6)
    caja(g, m, -0.25, 0.25, 0.6, 1.2, -0.4, -0.1, "chapa_pintada")
    cil(g, m, 0.1, 3.0, 0.05, 0.16, 0.12, 0.28, "baliza_roja", lados=10)
    cil(g, m, 0.1, 3.28, 0.05, 0.14, 0.1, 0.05, "metal_osc", lados=10)
    g.ancla("baliza", 0.1, 3.15, 0.05)
    g.ancla("luz", 0.1, 3.15, 0.05, 1.0, 0.12, 0.05, 9.0)
    solido(g, -0.5, 0.5, 0, 3.0, -0.5, 0.5)
    return fin(g, "ru_baliza", (1.2, 1.2), 3.4)


# ============================================================ COMUN

def _escombros(nombre, semilla, r, n):
    g = G(semilla)
    m = M()
    rnd = random.Random(semilla)
    escombro_monton(g, m, rnd, 0, 0, r, n=n)
    for i in range(max(2, n // 4)):
        mc = m.hijo((rnd.uniform(-r, r) * 0.6, 0.2, rnd.uniform(-r, r) * 0.6),
                    rot(yaw=rnd.uniform(0, 360), pitch=rnd.uniform(-20, 20), roll=rnd.uniform(-20, 20)))
        caja(g, mc, -0.6, 0.6, -0.15, 0.15, -0.4, 0.4, "hormigon_viejo")
        hierros(g, mc, rnd, -0.5, 0.5, 0.1, 0.0, n=2, largo=0.7)
    solido(g, -r * 0.6, r * 0.6, 0, 0.7, -r * 0.6, r * 0.6)
    return fin(g, nombre, (2 * r + 1.4, 2 * r + 1.4), 1.4)


def ru_vigas():
    """Pila de perfiles de acero (vigas en doble T) caidos unos sobre otros."""
    g = G(4001)
    m = M()
    rnd = random.Random(4001)
    for i in range(6):
        mv = m.hijo((rnd.uniform(-1, 1), 0.2 + i * 0.22, rnd.uniform(-1, 1)),
                    rot(yaw=rnd.uniform(-30, 30) + (90 if i % 2 else 0), roll=rnd.uniform(-8, 8)))
        l = rnd.uniform(4.0, 7.0)
        k = rnd.choice(("oxido_claro", "oxido_osc", "chapa_pintada"))
        caja(g, mv, -l / 2, l / 2, -0.2, -0.16, -0.15, 0.15, k)
        caja(g, mv, -l / 2, l / 2, 0.16, 0.2, -0.15, 0.15, k)
        caja(g, mv, -l / 2, l / 2, -0.16, 0.16, -0.025, 0.025, k)
    solido(g, -2.5, 2.5, 0, 1.2, -2.5, 2.5)
    return fin(g, "ru_vigas", (6.0, 6.0), 1.6)


def ru_bidones():
    g = G(4002)
    m = M()
    rnd = random.Random(4002)
    for i in range(9):
        x, z = rnd.uniform(-1.6, 1.6), rnd.uniform(-1.6, 1.6)
        k = rnd.choice(("oxido_claro", "rojo_desvaido", "chapa_verde", "oxido_osc"))
        if rnd.random() < 0.6:
            cil(g, m, x, 0, z, 0.3, 0.3, 0.9, k, lados=10)
            cil(g, m, x, 0.3, z, 0.31, 0.31, 0.04, "oxido_osc", lados=10)
        else:
            cil(g, m.hijo((x, 0.3, z), rot(yaw=rnd.uniform(0, 180), roll=90)), 0, -0.45, 0, 0.3, 0.3, 0.9, k, lados=10)
    roca(g, m, 0.3, 0.0, 0.2, 1.4, 0.1, 1.0, "hollin", 4200, n=10)   # la mancha
    solido(g, -1.6, 1.6, 0, 0.9, -1.6, 1.6)
    return fin(g, "ru_bidones", (4.0, 4.0), 1.0)


def ru_cajas():
    g = G(4003)
    m = M()
    rnd = random.Random(4003)
    for i in range(7):
        mc = m.hijo((rnd.uniform(-1.5, 1.5), 0.0 if i < 5 else 0.9, rnd.uniform(-1.5, 1.5)),
                    rot(yaw=rnd.uniform(0, 90), roll=rnd.uniform(-10, 10) if i >= 5 else 0))
        l = rnd.uniform(0.8, 1.2)
        k = rnd.choice(("madera", "madera_clara", "chapa_verde"))
        if rnd.random() < 0.35:
            # reventada: sin tapa y con tablas sueltas
            caja(g, mc, -l / 2, l / 2, 0, 0.08, -l / 2, l / 2, k)
            caja(g, mc, -l / 2, -l / 2 + 0.06, 0, l * 0.7, -l / 2, l / 2, k)
            caja(g, mc, l / 2 - 0.06, l / 2, 0, l * 0.5, -l / 2, l / 2, k)
            caja(g, mc.hijo((0, 0.05, l), rot(yaw=20)), -l / 2, l / 2, 0, 0.04, -0.08, 0.08, k)
        else:
            caja(g, mc, -l / 2, l / 2, 0, l * 0.8, -l / 2, l / 2, k)
            caja(g, mc, -l / 2 - 0.02, l / 2 + 0.02, 0.1, 0.18, -l / 2 - 0.02, l / 2 + 0.02, "oxido_osc")
    solido(g, -1.6, 1.6, 0, 1.0, -1.6, 1.6)
    return fin(g, "ru_cajas", (4.0, 4.0), 1.8)


def ru_valla():
    """Tramo de valla de malla: postes torcidos, la malla rajada y un trozo por el suelo."""
    g = G(4004)
    m = M()
    rnd = random.Random(4004)
    for i in range(5):
        x = -4.0 + i * 2.0
        inc = rnd.uniform(-10, 10) if i != 3 else 35
        mp = m.hijo((x, 0, 0), rot(roll=inc))
        tubo(g, mp, (0, -0.5, 0), (0, 2.3, 0), 0.05, "chapa", lados=5)
        tubo(g, mp, (0, 2.3, 0), (0, 2.6, -0.3), 0.03, "chapa", lados=4)
    for y in (0.1, 1.1, 2.2):
        tubo(g, m, (-4.0, y, 0), (1.6, y, 0), 0.025, "chapa", lados=4)
    # la malla: rombos de alambre (tubos finos) en los dos primeros vanos
    for i in range(14):
        x = -4.0 + i * 0.4
        tubo(g, m, (x, 0.1, 0), (x + 0.8, 2.2, 0), 0.01, "metal_osc", lados=3)
        tubo(g, m, (x + 0.8, 0.1, 0), (x, 2.2, 0), 0.01, "metal_osc", lados=3)
    # el tramo caido
    mf = m.hijo((3.0, 0.05, -0.8), rot(yaw=15, pitch=-88))
    tubo(g, mf, (-1.0, 0, 0), (1.0, 0, 0), 0.025, "chapa", lados=4)
    tubo(g, mf, (-1.0, 2.0, 0), (1.0, 2.0, 0), 0.025, "chapa", lados=4)
    for i in range(5):
        x = -1.0 + i * 0.4
        tubo(g, mf, (x, 0, 0), (x + 0.4, 2.0, 0), 0.01, "metal_osc", lados=3)
    solido(g, -4.0, 1.6, 0, 2.2, -0.1, 0.1)
    return fin(g, "ru_valla", (9.0, 2.0), 2.6, bisel=0.0)


def ru_vehiculo():
    """Camion de mina abandonado: ruedas reventadas, cabina sin cristales y caja oxidada, escorado."""
    g = G(4005)
    m = M()
    rnd = random.Random(4005)
    mv = m.hijo((0, 0.0, 0), rot(roll=6, pitch=-2))
    for (x, z, hund) in ((-2.0, -1.3, 0.2), (-2.0, 1.3, 0.0), (1.8, -1.3, 0.35), (1.8, 1.3, 0.05)):
        mr = mv.hijo((x, 0.75 - hund, z), rot(pitch=90))
        cil(g, mr, 0, -0.3, 0, 0.75, 0.75, 0.6, "goma", lados=12)
        cil(g, mr, 0, -0.32, 0, 0.35, 0.35, 0.64, "oxido_osc", lados=8)
    caja(g, mv, -3.0, 3.0, 0.8, 1.2, -1.0, 1.0, "oxido_osc")
    # cabina
    caja(g, mv, 1.8, 3.2, 1.2, 2.8, -1.1, 1.1, "chapa_pintada")
    caja(g, mv, 3.19, 3.22, 1.9, 2.6, -0.9, 0.9, "cristal_roto")
    caja(g, mv, 1.8, 3.2, 2.8, 2.95, -1.15, 1.15, "oxido_claro")
    caja(g, mv, 2.2, 2.9, 1.9, 2.6, 1.09, 1.12, "hueco")
    caja(g, mv.hijo((2.2, 1.3, 1.12), rot(yaw=60)), 0, 0.9, 0, 1.4, 0, 0.05, "chapa_pintada")    # la puerta abierta
    # caja volquete, medio levantada
    mc = mv.hijo((-3.0, 1.2, 0), rot(roll=-14))
    caja(g, mc, 0, 4.6, 0, 0.12, -1.25, 1.25, "oxido_claro")
    for z in (-1.25, 1.25):
        caja(g, mc, 0, 4.6, 0, 1.2, z - 0.06, z + 0.06, rnd.choice(OXIDOS))
    caja(g, mc, 0, 0.12, 0, 1.2, -1.25, 1.25, "oxido_osc")
    tubo(g, mv, (-2.2, 1.2, 0), (-1.6, 2.0, 0), 0.1, "chapa", lados=6)
    roca(g, m, -1.5, 0.0, 0.0, 2.0, 0.4, 1.5, "tierra", 4500, n=10)
    solido(g, -3.0, 3.2, 0, 2.9, -1.4, 1.4)
    return fin(g, "ru_vehiculo", (6.6, 3.4), 3.0)


def _rocas(nombre, semilla, n, r):
    g = G(semilla)
    m = M()
    rnd = random.Random(semilla)
    for i in range(n):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, r) if i else 0.0
        s = rnd.uniform(0.6, 1.0) * (1.6 if i == 0 else 1.0)
        roca(g, m, math.cos(a) * d, -0.2 + s * 0.3, math.sin(a) * d, s * 1.4, s * 1.0, s * 1.2, rnd.choice(("roca", "roca", "musgo" if i % 3 == 0 else "roca")),
             semilla * 10 + i, n=14)
        if i == 0:
            solido(g, -s, s, 0, s * 1.2, -s, s)
    return fin(g, nombre, (2 * r + 2.0, 2 * r + 2.0), 2.0)


def _losa(nombre, semilla, L, W):
    """Losa de cimentacion rota en placas, algunas levantadas, con matojos (musgo) en las juntas."""
    g = G(semilla)
    m = M()
    rnd = random.Random(semilla)
    nx, nz = int(L / 2.5), int(W / 2.5)
    for i in range(nx):
        for j in range(nz):
            if rnd.random() < 0.12:
                continue
            x0 = -L / 2 + i * L / nx + 0.06
            z0 = -W / 2 + j * W / nz + 0.06
            mc = m.hijo((x0 + L / nx / 2, 0.0, z0 + W / nz / 2),
                        rot(yaw=rnd.uniform(-3, 3), pitch=rnd.uniform(-4, 4) if rnd.random() < 0.3 else 0, roll=rnd.uniform(-3, 3)))
            caja(g, mc, -L / nx / 2 + 0.06, L / nx / 2 - 0.06, -0.8, rnd.uniform(0.12, 0.2), -W / nz / 2 + 0.06, W / nz / 2 - 0.06,
                 rnd.choice(("hormigon_viejo", "hormigon_viejo", "hormigon_mancha")))
    for i in range(nx * nz // 3):
        roca(g, m, rnd.uniform(-L / 2, L / 2), 0.1, rnd.uniform(-W / 2, W / 2), 0.35, 0.18, 0.35, "musgo", semilla * 10 + i, n=8)
    # pernos de anclaje de lo que hubo encima
    for i in range(4):
        x, z = rnd.uniform(-L / 3, L / 3), rnd.uniform(-W / 3, W / 3)
        for dx in (-0.2, 0.2):
            tubo(g, m, (x + dx, 0.1, z), (x + dx, 0.45, z), 0.03, "oxido_osc", lados=4)
    return fin(g, nombre, (L, W), 0.5)


def ru_campamento():
    """Campamento de chatarreros: una lona tendida contra un trozo de chapa, hoguera con brasas,
    sacos, bidones y la chatarra que han ido juntando."""
    g = G(4006)
    m = M()
    rnd = random.Random(4006)
    # la lona
    for x in (-1.8, 1.8):
        tubo(g, m, (x, 0, 1.4), (x, 2.0, 1.4), 0.05, "madera", lados=5)
    caja(g, m.hijo((0, 2.0, 1.4), rot(pitch=24)), -2.1, 2.1, -0.02, 0.02, -2.6, 0.0, "lona_vieja")
    caja(g, m, -2.2, 2.2, 0.0, 2.2, 1.45, 1.55, "oxido_claro")
    caja(g, m, -1.4, 1.4, 0.0, 0.2, -0.4, 1.3, "lona_parda")         # el jergon
    for i in range(3):
        roca(g, m, -1.8 + i * 0.5, 0.25, 1.0, 0.3, 0.3, 0.25, "lona_vieja", 4600 + i, n=8)   # sacos
    # la hoguera: corro de piedras, brasas y una olla en su tripode
    for j in range(9):
        a = math.tau * j / 9
        roca(g, m, math.cos(a) * 0.7, 0.1, -2.6 + math.sin(a) * 0.7, 0.2, 0.18, 0.2, "roca", 4700 + j, n=8)
    caja(g, m, -0.5, 0.5, 0.0, 0.08, -3.1, -2.1, "ceniza")
    for j in range(4):
        tubo(g, m, (-0.35 + j * 0.25, 0.1, -2.9), (-0.2 + j * 0.15, 0.2, -2.3), 0.07, "brasa", lados=5)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 0.6, 0, -2.6 + math.sin(a) * 0.6), (0, 1.2, -2.6), 0.03, "oxido_osc", lados=4)
    cil(g, m, 0, 0.55, -2.6, 0.22, 0.25, 0.35, "metal_osc", lados=8)
    g.ancla("luz", 0.0, 0.4, -2.6, 1.0, 0.45, 0.15, 11.0)
    # la chatarra juntada
    for i in range(5):
        mc = m.hijo((3.0 + rnd.uniform(-0.6, 0.6), 0.1 + i * 0.1, -1.0 + rnd.uniform(-1, 1)), rot(yaw=rnd.uniform(0, 360), pitch=rnd.uniform(-20, 20)))
        poli(g, mc.hijo(R=rot(pitch=90)), dentado(rnd, 1.2, 0.9), 0.05, rnd.choice(("casco_nave", "oxido_claro", "chapa")))
    cil(g, m, -3.0, 0, -1.0, 0.3, 0.3, 0.9, "rojo_desvaido", lados=10)
    cil(g, m, -3.3, 0, -0.3, 0.3, 0.3, 0.9, "oxido_claro", lados=10)
    solido(g, -2.2, 2.2, 0, 2.2, 1.4, 1.6)
    return fin(g, "ru_campamento", (7.4, 6.0), 2.6)


def ru_cartel():
    """Cartel de aviso descolorido, torcido sobre dos postes: franjas de peligro y una calavera esquematica."""
    g = G(4007)
    m = M()
    mc = m.hijo((0, 0, 0), rot(roll=-6))
    for x in (-0.9, 0.9):
        tubo(g, mc, (x, -0.4, 0), (x, 2.2, 0), 0.05, "oxido_osc", lados=4)
    caja(g, mc, -1.2, 1.2, 1.2, 2.3, -0.06, -0.02, "blanco_sucio")
    for i in range(5):
        x = -1.1 + i * 0.5
        g.hexa([mc.p(x, 1.2, -0.065), mc.p(x + 0.22, 1.2, -0.065), mc.p(x + 0.42, 1.45, -0.065), mc.p(x + 0.2, 1.45, -0.065),
                mc.p(x, 1.2, -0.07), mc.p(x + 0.22, 1.2, -0.07), mc.p(x + 0.42, 1.45, -0.07), mc.p(x + 0.2, 1.45, -0.07)], "franja_aviso")
    g.esfera(*mc.p(0, 1.9, -0.07), 0.22, "hollin", lados=8, anillos=4, achat=0.3)
    caja(g, mc, -0.12, 0.12, 1.55, 1.68, -0.08, -0.06, "hollin")
    solido(g, -1.2, 1.2, 0, 2.3, -0.1, 0.1)
    return fin(g, "ru_cartel", (2.6, 0.6), 2.4)


# ============================================================ lista y exportacion

def _piezas():
    return [
        # silo de extraccion
        ("ru_silo_a", ru_silo_a), ("ru_silo_b", ru_silo_b), ("ru_silo_c", ru_silo_c),
        ("ru_torre_extraccion", ru_torre_extraccion), ("ru_nave_a", ru_nave_a), ("ru_nave_b", ru_nave_b),
        ("ru_cinta", ru_cinta), ("ru_tolva", ru_tolva), ("ru_deposito_caido", ru_deposito_caido),
        ("ru_tuberias", ru_tuberias), ("ru_muro_a", ru_muro_a), ("ru_muro_b", ru_muro_b), ("ru_muro_c", ru_muro_c),
        # carguero
        ("ru_proa", ru_proa), ("ru_casco_a", ru_casco_a), ("ru_casco_b", ru_casco_b), ("ru_casco_c", ru_casco_c),
        ("ru_costillas", ru_costillas), ("ru_motor", ru_motor), ("ru_ala", ru_ala), ("ru_aleta", ru_aleta),
        ("ru_contenedor_a", ru_contenedor_a), ("ru_contenedor_b", ru_contenedor_b), ("ru_placas", ru_placas),
        ("ru_surco", ru_surco),
        # estacion meteorologica
        ("ru_mastil_caido", ru_mastil_caido), ("ru_mastil_roto", ru_mastil_roto), ("ru_radomo", ru_radomo),
        ("ru_parabolica", ru_parabolica), ("ru_modulo_a", ru_modulo_a), ("ru_modulo_b", ru_modulo_b),
        ("ru_garita", ru_garita), ("ru_paneles", ru_paneles), ("ru_baliza", ru_baliza),
        # comun
        ("ru_escombros_a", lambda: _escombros("ru_escombros_a", 4101, 1.6, 9)),
        ("ru_escombros_b", lambda: _escombros("ru_escombros_b", 4102, 2.6, 16)),
        ("ru_escombros_c", lambda: _escombros("ru_escombros_c", 4103, 1.0, 6)),
        ("ru_vigas", ru_vigas), ("ru_bidones", ru_bidones), ("ru_cajas", ru_cajas), ("ru_valla", ru_valla),
        ("ru_vehiculo", ru_vehiculo),
        ("ru_rocas_a", lambda: _rocas("ru_rocas_a", 4301, 5, 2.0)), ("ru_rocas_b", lambda: _rocas("ru_rocas_b", 4302, 3, 1.2)),
        ("ru_losa_a", lambda: _losa("ru_losa_a", 4401, 12.0, 10.0)), ("ru_losa_b", lambda: _losa("ru_losa_b", 4402, 7.5, 7.5)),
        ("ru_campamento", ru_campamento), ("ru_cartel", ru_cartel),
    ]


def construye_todo(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("ru_"):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("ru_") and me.users == 0:
            bpy.data.meshes.remove(me)
    obs = []
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        obs.append(fn())
    return obs


def _escribe(datos):
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_todo():
    obs = construye_todo()
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    _escribe({"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS})
    return res


def genera_solo(nombres):
    obs = construye_todo(nombres)
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
    except Exception:
        viejo = {}
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k in nombres})
    _escribe(viejo)
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[RUINAS] %-24s %4d KB  %5d caras" % (nombre, kb, caras))
