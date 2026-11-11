# KIT DE LOS PUEBLOS DE LA NIEVE: las piezas con que server/pueblos_nieve.js monta, de una semilla, cada
# puesto de carga de los planetas helados (y de los que caen en un casquete polar). Mismo sistema que el
# del desierto (tools/blender_pueblo_kit.py, del que se reutilizan G, objeto_blando, _une_materiales,
# exporta y los detalles sueltos), con prefijo pn_ y su propia carpeta:
#   client/assets/pueblo_nieve/pn_<pieza>.glb  +  kit.json  (copia en server/pueblo_nieve_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_nieve_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()            # o ns["genera_solo"](["pn_modulo_a", ...]) / ns["construye_todo"](["..."])
#
# COORDENADAS: las del kit del desierto. Ejes de GODOT (x, y arriba, z), metros, origen en el centro de la
# huella a ras de suelo y el FRENTE de cada pieza mirando a -Z. Aqui el generador SI gira en cualquier
# angulo (el pueblo es radial: los modulos miran a la plataforma), asi que las cajas solidas se giran
# en el cliente con la pieza.
#
# EL ESTILO (las once laminas del usuario): base polar low-poly de aristas blandas. Plataforma circular
# oscura con anillo naranja encendido en el centro; alrededor, MODULOS CAPSULA blancos (seccion de
# esquinas redondeadas) con franjas negras gruesas, ventanas naranjas encendidas, puerta en la testa con
# marco de luz, patin de acero y nieve acumulada encima con carambanos; PASARELAS de rejilla con
# barandilla entre cada puerta y la plataforma. Fuera: CUPULAS GEODESICAS de cristal encendido (naranja,
# amarillo, azul) unidas por TUNELES de cristal, cupulas octogonales, parabolicas, torres de radio,
# ROCAS DE HIELO enormes (caras azules, nieve encima), CRISTALES azules, PINOS nevados en capas,
# farolas bajas, depositos con cinchas, cajas, vehiculos oruga.
#
# ANCLAS (ademas de las del desierto: luz, baliza, luzbahia, terminal, mira, puestero, puerta, sala...):
#   puerto   boca de una cupula para enganchar un tunel: [x, y, z, lado]  (lado: cuartos de vuelta)
#   humo     respiradero que echa vaho (el cliente pone el vapor): [x, y, z]
#   boca     extremo delantero de la pasarela de un modulo (donde empieza la pasarela): [x, y, z]

import bpy
import json
import math
import os
import random
from mathutils import Vector

_D = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_kit.py", encoding="utf-8").read(), _D)
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
digito = _D["digito"]
digito_pared = _D["digito_pared"]
plato = _D["plato"]
SEGMENTOS = _D["SEGMENTOS"]

SALIDA = r"E:\naves mmo\client\assets\pueblo_nieve"
SERVIDOR = r"E:\naves mmo\server\pueblo_nieve_kit.json"
os.makedirs(SALIDA, exist_ok=True)
_D["SALIDA"] = SALIDA

# --- materiales nuevos (los del desierto siguen valiendo: metal, gris_tec, naranja_tec, pantalla...)
MT.update({
    "nieve": material("pn_nieve", (0.90, 0.93, 0.98), 0.85),
    "nieve_sombra": material("pn_nieve_sombra", (0.70, 0.79, 0.92), 0.9),
    "hielo": material("pn_hielo", (0.40, 0.66, 0.93), 0.35),
    "hielo_osc": material("pn_hielo_osc", (0.27, 0.48, 0.76), 0.35),
    "roca_hielo": material("pn_roca_hielo", (0.42, 0.63, 0.92), 0.6),
    "casco": material("pn_casco", (0.80, 0.81, 0.82), 0.5),
    "casco_gris": material("pn_casco_gris", (0.52, 0.56, 0.61), 0.55),
    "casco_azul": material("pn_casco_azul", (0.36, 0.45, 0.58), 0.55),
    "franja": material("pn_franja", (0.07, 0.08, 0.10), 0.6),
    "chasis": material("pn_chasis", (0.14, 0.15, 0.17), 0.6, 0.4),
    "rejilla": material("pn_rejilla", (0.24, 0.26, 0.29), 0.55, 0.5),
    "naranja": material("pn_naranja", (0.95, 0.42, 0.07), 0.55),
    "cobre": material("pn_cobre", (0.55, 0.30, 0.16), 0.5, 0.5),
    "pad": material("pn_pad", (0.11, 0.11, 0.12), 0.8),
    "pad_borde": material("pn_pad_borde", (0.26, 0.26, 0.28), 0.75),
    "pino": material("pn_pino", (0.09, 0.22, 0.17), 0.9),
    "pino_claro": material("pn_pino_claro", (0.13, 0.30, 0.22), 0.9),
    "tronco_osc": material("pn_tronco_osc", (0.20, 0.14, 0.10), 0.95),
    "hormigon_frio": material("pn_hormigon_frio", (0.55, 0.57, 0.60), 0.9),
    # --- lo que brilla o se transparenta (se queda en su propio material)
    "ventana": material("pn_ventana", (1.0, 0.62, 0.25), 0.4, 0.0, (1.0, 0.50, 0.16), 4.0),
    "luz_ambar": material("pn_luz_ambar", (1.0, 0.70, 0.30), 0.4, 0.0, (1.0, 0.58, 0.20), 6.0),
    "anillo": material("pn_anillo", (1.0, 0.55, 0.15), 0.4, 0.0, (1.0, 0.45, 0.08), 5.0),
    "luz_verde": material("pn_luz_verde", (0.3, 1.0, 0.4), 0.4, 0.0, (0.25, 1.0, 0.35), 5.0),
    "luz_roja": material("pn_luz_roja", (1.0, 0.2, 0.1), 0.4, 0.0, (1.0, 0.12, 0.05), 5.0),
    "cristal_naranja": material("pn_cristal_naranja", (1.0, 0.55, 0.20), 0.15, 0.0, (1.0, 0.42, 0.10), 1.6, 0.62),
    "cristal_amarillo": material("pn_cristal_amarillo", (1.0, 0.80, 0.30), 0.15, 0.0, (1.0, 0.68, 0.18), 1.5, 0.62),
    "cristal_azul": material("pn_cristal_azul", (0.40, 0.75, 1.0), 0.15, 0.0, (0.25, 0.62, 1.0), 1.3, 0.6),
    "cristal_tunel": material("pn_cristal_tunel", (0.62, 0.80, 0.92), 0.1, 0.0, (0.55, 0.62, 0.70), 0.25, 0.38),
    "cristal_burbuja": material("pn_cristal_burbuja", (0.95, 0.80, 0.55), 0.08, 0.0, (1.0, 0.62, 0.30), 0.35, 0.42),
    "cristal_cabina": material("pn_cristal_cabina", (0.35, 0.50, 0.62), 0.1, 0.3, None, 0.0, 0.7),
    "cristal_hielo": material("pn_cristal_hielo", (0.55, 0.82, 1.0), 0.2, 0.0, (0.25, 0.55, 0.95), 0.7, 0.85),
})

# Al color de vertice (factor de albedo, suciedad -aqui es ESCARCHA: cuanto se le pega la nieve-).
# La nieve no puede pasar de ~0,7 o el sol del juego la quema.
UNIDOS.update({
    "nieve": (0.74, 0.0), "nieve_sombra": (0.78, 0.0), "hielo": (0.8, 0.1), "hielo_osc": (0.85, 0.1),
    "roca_hielo": (0.78, 0.2), "casco": (0.74, 0.3), "casco_gris": (0.8, 0.3), "casco_azul": (0.8, 0.3),
    "franja": (1.0, 0.03), "chasis": (1.0, 0.35), "rejilla": (0.9, 0.3), "naranja": (0.8, 0.25),
    "cobre": (0.9, 0.3), "pad": (1.0, 0.0), "pad_borde": (0.9, 0.1), "pino": (1.0, 0.1),
    "pino_claro": (1.0, 0.1), "tronco_osc": (1.0, 0.2), "hormigon_frio": (0.8, 0.4),
})
# Aristas blandas (bisel gordo): la nieve, el hielo y los cascos de los modulos.
_D["ADOBE"] = {"nieve", "nieve_sombra", "roca_hielo", "casco", "casco_gris", "casco_azul", "naranja"}
_D["MAT_UNIDO"] = material("pn_unido", (1.0, 1.0, 1.0), 0.8)
# Lo de dentro (cantina y tienda) va en otro material unico: el cliente no le pone nieve encima.
MAT_EXTERIOR = _D["MAT_UNIDO"]
MAT_DENTRO = material("pn_unido_dentro", (1.0, 1.0, 1.0), 0.8)


def objeto_dentro(g, nombre, huella, alto):
    _D["MAT_UNIDO"] = MAT_DENTRO
    try:
        return g.objeto(nombre, huella, alto, bisel=0.0)
    finally:
        _D["MAT_UNIDO"] = MAT_EXTERIOR

COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
for _t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
    _t.clear()


def rq(x, z, lado):
    for _ in range(lado % 4):
        x, z = -z, x
    return x, z


# ============================================================ primitivas de este kit

def prisma_tri(g, a, b, c, n, grueso, k):
    """Placa triangular (a, b, c: puntos en ejes de Godot del marco actual) con grueso hacia -n."""
    p = g.p
    base = len(p.v)
    nn = Vector(n).normalized() * grueso
    for q in (a, b, c):
        p.v.append(g._v(*q))
    for q in (a, b, c):
        qq = Vector(q) - nn
        p.v.append(g._v(qq.x, qq.y, qq.z))
    i = g.i(k)
    p.f.append(([base, base + 1, base + 2], i))
    p.f.append(([base + 5, base + 4, base + 3], i))
    for j in range(3):
        j2 = (j + 1) % 3
        p.f.append(([base + j, base + 3 + j, base + 3 + j2, base + j2], i))


def solido_libre(g, pts, y0, y1, k, invertir=False):
    """Prisma vertical de planta (x, z) cualquiera (convexa) entre y0 e y1."""
    g.poligono(pts, y0, y1, k)


def peñasco(g, cx, cy, cz, sx, sy, sz, semilla, k_lado="roca_hielo", k_techo="nieve", k_bajo="hielo_osc",
            sub=1, techo_desde=0.45, aplasta=0.0):
    """Roca facetada: icosaedro (sub veces subdividido), deformado con ruido y escalado; cada cara se
    pinta por su normal (nieve encima, hielo en los lados, hielo oscuro debajo). Se dibuja con caras
    sueltas (low-poly de aristas vivas, como las laminas)."""
    a = random.Random(semilla)
    t = (1 + 5 ** 0.5) / 2
    vs = [Vector(v).normalized() for v in ((-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t),
                                            (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1))]
    fs = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
          (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7),
          (9, 8, 1)]
    for _ in range(sub):
        medio = {}
        nf = []

        def m(i, j):
            key = (min(i, j), max(i, j))
            if key not in medio:
                vs.append(((vs[i] + vs[j]) / 2).normalized())
                medio[key] = len(vs) - 1
            return medio[key]
        for (i, j, l) in fs:
            ij, jl, li = m(i, j), m(j, l), m(l, i)
            nf += [(i, ij, li), (j, jl, ij), (l, li, jl), (ij, jl, li)]
        fs = nf
    # deformar: radio con ruido grande (dos ondas) y un poco de azar por vertice
    f1 = [a.uniform(0, 6.28) for _ in range(3)]
    pts = []
    for v in vs:
        r = 1.0 + 0.16 * math.sin(2.1 * v.x + f1[0]) * math.cos(1.7 * v.z + f1[1]) + 0.1 * math.sin(3.3 * v.y + f1[2])
        r *= a.uniform(0.9, 1.08)
        q = v * r
        y = q.y
        if y < -0.2:
            y = -0.2 + (y + 0.2) * 0.35       # la base, chata (asienta en el suelo)
        if aplasta and y > 0:
            y *= 1.0 - aplasta
        pts.append(Vector((cx + q.x * sx, cy + y * sy, cz + q.z * sz)))
    p = g.p
    for (i, j, l) in fs:
        A, B, C = pts[i], pts[j], pts[l]
        n = (B - A).cross(C - A)
        if n.length < 1e-9:
            continue
        n.normalize()
        if n.dot((A + B + C) / 3 - Vector((cx, cy, cz))) < 0:
            B, C = C, B
            n = -n
        k = k_techo if n.y > techo_desde else (k_bajo if n.y < -0.35 else k_lado)
        b = len(p.v)
        for q in (A, B, C):
            p.v.append(g._v(q.x, q.y, q.z))
        p.f.append(([b, b + 1, b + 2], g.i(k)))


def perfil_capsula(w, h, rr, base=0.0, n=4, rb=0.12):
    """Seccion de un modulo: rectangulo de w x (h-base) con las esquinas de arriba redondeadas (radio
    rr) y un chaflan pequeño abajo. Puntos (x, y) en sentido antihorario."""
    pts = [(-w / 2 + rb, base), (w / 2 - rb, base), (w / 2, base + rb)]
    for i in range(n + 1):
        an = (math.pi / 2) * i / n
        pts.append((w / 2 - rr + math.cos(an) * rr, h - rr + math.sin(an) * rr))
    for i in range(n + 1):
        an = math.pi / 2 + (math.pi / 2) * i / n
        pts.append((-w / 2 + rr + math.cos(an) * rr, h - rr + math.sin(an) * rr))
    pts.append((-w / 2, base + rb))
    # sin puntos repetidos
    out = []
    for q in pts:
        if not out or abs(out[-1][0] - q[0]) + abs(out[-1][1] - q[1]) > 1e-4:
            out.append(q)
    return out


def rect_redondo(cx, cy, w, h, r, n=3):
    """Contorno (x, y) de un rectangulo de esquinas redondas (ventanas y puertas de los modulos)."""
    r = min(r, w / 2 - 0.01, h / 2 - 0.01)
    pts = []
    for (ox, oy, a0) in ((w / 2 - r, h / 2 - r, 0.0), (-w / 2 + r, h / 2 - r, math.pi / 2),
                         (-w / 2 + r, -h / 2 + r, math.pi), (w / 2 - r, -h / 2 + r, 1.5 * math.pi)):
        for i in range(n + 1):
            an = a0 + (math.pi / 2) * i / n
            pts.append((cx + ox + math.cos(an) * r, cy + oy + math.sin(an) * r))
    return pts


def ventana_redonda(g, x, y, zw, w=0.95, h=0.7, k="ventana", marco="franja"):
    """Ventana de modulo en una cara que es el plano z = zw y mira a -Z: marco oscuro de esquinas
    redondas, cristal encendido un pelo hundido y un parteluz."""
    g.placa(rect_redondo(x, y, w + 0.16, h + 0.16, 0.16), zw + 0.02, zw - 0.05, marco)
    g.placa(rect_redondo(x, y, w, h, 0.11), zw - 0.05, zw - 0.065, k)
    if w > 0.8:
        g.caja(x - 0.025, x + 0.025, y - h / 2, y + h / 2, zw - 0.08, zw - 0.06, marco)


def carambanos(g, x0, x1, y, z, n, semilla, largo=0.45, eje="x"):
    """Una fila de carambanos colgando de un alero: de x0 a x1 a lo largo de `eje` ("x" o "z"), con la
    otra coordenada fija en `z`."""
    a = random.Random(semilla)
    for k in range(n):
        t = x0 + (x1 - x0) * (k + a.uniform(0.2, 0.8)) / n
        if a.random() < 0.25:
            continue
        l = largo * a.uniform(0.35, 1.0)
        q = z + a.uniform(-0.03, 0.03)
        x, zz = (t, q) if eje == "x" else (q, t)
        g.cil(x, y - l, zz, 0.004, a.uniform(0.035, 0.06), l, "hielo", lados=5)


def nieve_encima(g, perfil, z0, z1, grueso=0.2, desde=0.55, semilla=1):
    """Capa de nieve sobre la parte de arriba de un perfil extruido en Z (techo de un modulo): los
    puntos del perfil cuya normal mira arriba, empujados hacia fuera `grueso` (con ondulacion)."""
    a = random.Random(semilla)
    n = len(perfil)
    tramo = []
    for i in range(n):
        p0 = Vector((perfil[i - 1][0], perfil[i - 1][1]))
        p1 = Vector((perfil[i][0], perfil[i][1]))
        p2 = Vector((perfil[(i + 1) % n][0], perfil[(i + 1) % n][1]))
        t = (p2 - p0)
        nor = Vector((t.y, -t.x)).normalized()
        if nor.y > desde:
            tramo.append((p1, nor))
    if len(tramo) < 2:
        return
    # en orden de x creciente
    tramo.sort(key=lambda q: q[0].x)
    fuera, dentro = [], []
    for j, (p, nor) in enumerate(tramo):
        e = grueso * (0.55 if j in (0, len(tramo) - 1) else a.uniform(0.85, 1.15))
        q = p + nor * e
        fuera.append((q.x, q.y))
        q2 = p - nor * 0.02
        dentro.append((q2.x, q2.y))
    g.placa(fuera + dentro[::-1], z0, z1, "nieve")


def ventisquero(g, cx, cz, largo, ancho, alto, giro, semilla, k="nieve"):
    """Monticulo de nieve arrimado (al pie de un modulo o de una roca): una loma blanda facetada."""
    c, s = math.cos(giro), math.sin(giro)
    a = random.Random(semilla)
    # dos lomas solapadas, una mas larga y otra mas alta
    for (dx, sx, sy, sz) in ((0.0, largo / 2, alto, ancho / 2), (a.uniform(-0.25, 0.25) * largo, largo * 0.3, alto * 1.25, ancho * 0.4)):
        peñasco_rot(g, cx + dx * c, cz + dx * s, sx, sy, sz, giro, semilla + int(sx * 10), k, "nieve_sombra")


def peñasco_rot(g, cx, cz, sx, sy, sz, giro, semilla, k_techo="nieve", k_lado="nieve_sombra", k_bajo=None,
                sub=1, techo_desde=0.3, aplasta=0.0, cy=-0.05):
    """Un peñasco girado `giro` en planta y puesto en (cx, cz) del marco actual."""
    p = g.p
    antes = len(p.v)
    peñasco(g, 0.0, cy, 0.0, sx, sy, sz, semilla, k_lado=k_lado, k_techo=k_techo, k_bajo=k_bajo or k_lado,
            techo_desde=techo_desde, sub=sub, aplasta=aplasta)
    c, s = math.cos(giro), math.sin(giro)
    ox, oy, _ = g._v(0.0, 0.0, 0.0)
    tx, ty, _ = g._v(cx, 0.0, cz)
    for i in range(antes, len(p.v)):
        x, y, z = p.v[i]
        dx, dy = x - ox, y - oy
        p.v[i] = (tx + dx * c - dy * s, ty + dx * s + dy * c, z)


# ============================================================ el modulo capsula

class Modulo:
    """Los numeros de un modulo cápsula: largo L (en z, la puerta en -Z), ancho W, alto H del casco,
    radio de las esquinas de arriba rr y altura del patin y0."""
    def __init__(self, L, W=4.4, H=3.7, rr=1.25, y0=0.5, casco="casco"):
        self.L, self.W, self.H, self.rr, self.y0, self.casco = L, W, H, rr, y0, casco


def franjas_z(m, extra=()):
    """Donde van las franjas negras a lo largo del modulo (en z)."""
    L = m.L
    zs = [-L / 2 + 0.22, L / 2 - 0.22]
    n = max(1, int(round((L - 1.5) / 2.9)))
    for k in range(1, n):
        zs.append(-L / 2 + k * L / n)
    return sorted(set([round(z, 3) for z in zs + list(extra)]))


def modulo_casco(g, m, semilla=1, ventanas=True, k_ventana="ventana", puerta=True, techo=True, bandas=None):
    """El casco de un modulo: seccion de capsula extruida en z, franjas negras gruesas (las de las testas,
    mas gruesas), ventanas encendidas en los costados, la puerta en la testa de -Z con marco de luz, el
    patin de acero con sus patas y la nieve encima con carambanos. Devuelve las z de las franjas."""
    a = random.Random(semilla)
    L, W, H, rr, y0 = m.L, m.W, m.H, m.rr, m.y0
    z0, z1 = -L / 2, L / 2
    perfil = perfil_capsula(W, y0 + H, rr, base=y0)
    g.placa(perfil, z0 + 0.12, z1 - 0.12, m.casco)
    g.solido(-W / 2, W / 2, 0.0, y0 + H, z0, z1)
    # testas: un plano algo hundido con un marco (el casco se ve como un tubo con tapa)
    tapa = perfil_capsula(W - 0.3, y0 + H - 0.15, rr - 0.15, base=y0 + 0.15)
    g.placa(tapa, z0 + 0.0, z0 + 0.14, m.casco)
    g.placa(tapa, z1 - 0.14, z1, m.casco)
    # franjas
    bandas = franjas_z(m) if bandas is None else bandas
    for z in bandas:
        ext = abs(abs(z) - (L / 2 - 0.22)) < 0.01
        d = 0.1 if ext else 0.07
        anch = 0.42 if ext else 0.3
        g.placa(perfil_capsula(W + 2 * d, y0 + H + d, rr + d, base=y0 - 0.02), z - anch / 2, z + anch / 2, "franja")
        # remaches de la franja
        for s in (-1, 1):
            g.caja(s * (W / 2 + d) - 0.03, s * (W / 2 + d) + 0.03, y0 + 0.6, y0 + 0.7, z - 0.06, z + 0.06, "gris_tec")
    # patin: dos largueros, travesaños y patas con zapata
    for s in (-1, 1):
        g.caja(s * (W / 2 - 0.5) - 0.12, s * (W / 2 - 0.5) + 0.12, y0 - 0.22, y0, z0 + 0.2, z1 - 0.2, "chasis")
    for z in (z0 + 0.5, 0.0, z1 - 0.5):
        g.caja(-W / 2 + 0.4, W / 2 - 0.4, y0 - 0.2, y0 - 0.05, z - 0.1, z + 0.1, "chasis")
        for s in (-1, 1):
            x = s * (W / 2 - 0.5)
            g.caja(x - 0.08, x + 0.08, -0.6, y0 - 0.2, z - 0.08, z + 0.08, "chasis")
            g.caja(x - 0.22, x + 0.22, -0.05, 0.06, z - 0.22, z + 0.22, "chasis")
    # nieve encima, que rebosa un poco por las testas, y carambanos en los aleros
    if techo:
        nieve_encima(g, perfil_capsula(W + 0.14, y0 + H + 0.07, rr + 0.07, base=y0), z0 + 0.05, z1 - 0.05,
                     grueso=0.3, semilla=semilla)
        # carambanos donde acaba la nieve, a cada lado
        # (el perfil va en pasos de 22,5 grados: el primero con la normal hacia arriba es el de 45)
        xs = W / 2 + 0.07 - (rr + 0.07) * (1 - 0.7071) + 0.05
        ys = y0 + H + 0.07 - (rr + 0.07) * (1 - 0.7071) + 0.02
        for s in (-1, 1):
            carambanos(g, z0 + 0.4, z1 - 0.4, ys, s * xs, max(3, int(L * 1.1)), semilla + s, 0.32, eje="z")
    # ventanas en los costados, entre franjas
    if ventanas:
        yv = y0 + min(1.55, H - rr - 0.45)
        for lado in (1, 3):
            g.push(0, 0, 0, lado)
            # en este marco la cara del costado es z = -W/2 y x recorre el modulo
            zw = -W / 2
            libres = []
            zs = [b for b in bandas]
            for j in range(len(zs) - 1):
                xa, xb = zs[j] + 0.35, zs[j + 1] - 0.35
                if xb - xa > 1.1:
                    libres.append((xa, xb))
            for (xa, xb) in libres:
                nv = max(1, int((xb - xa) / 1.25))
                for k in range(nv):
                    x = xa + (k + 0.5) * (xb - xa) / nv
                    xx = x if lado == 1 else -x
                    if a.random() < 0.93:
                        ventana_redonda(g, xx, yv, zw, w=min(1.05, (xb - xa) / nv - 0.4), h=0.72,
                                        k=k_ventana if a.random() < 0.85 else "cristal")
            g.pop()
    # costura de paneles a media altura y zocalo oscuro, en los dos costados
    for s in (-1, 1):
        x = s * W / 2
        g.caja(x - 0.025, x + 0.025, y0 + 0.95, y0 + 1.0, z0 + 0.3, z1 - 0.3, "casco_gris")
        g.caja(x - 0.035, x + 0.035, y0 + 0.12, y0 + 0.42, z0 + 0.3, z1 - 0.3, "franja")
        yc = y0 + H - rr * 0.7
        g.caja(x - s * 0.02 - 0.02, x - s * 0.02 + 0.02, yc, yc + 0.05, z0 + 0.3, z1 - 0.3, "casco_gris")
    if puerta:
        puerta_modulo(g, m, a)
    return bandas


def puerta_modulo(g, m, a):
    """La puerta en la testa de -Z: hueco oscuro, hojas grises con mirilla, marco naranja encendido (las
    laminas), luz encima, dos ventanucos verticales a los lados y un escalon de rejilla."""
    W, y0, z0 = m.W, m.y0, -m.L / 2
    zw = z0
    g.push(0, 0, zw, 0)
    yb = y0 + 0.05
    g.placa(rect_redondo(0.0, yb + 1.08, 1.5, 2.25, 0.18), 0.02, -0.06, "franja")
    g.placa(rect_redondo(0.0, yb + 1.08, 1.32, 2.08, 0.14), -0.06, -0.075, "anillo")
    g.placa(rect_redondo(0.0, yb + 1.06, 1.18, 1.96, 0.1), -0.075, -0.09, "gris_tec")
    g.caja(-0.015, 0.015, yb + 0.1, yb + 2.0, -0.1, -0.09, "franja")
    for s in (-1, 1):
        g.caja(s * 0.3 - 0.12, s * 0.3 + 0.12, yb + 1.25, yb + 1.6, -0.1, -0.088, "ventana")
        g.caja(s * 0.45 - 0.03, s * 0.45 + 0.03, yb + 0.95, yb + 1.05, -0.11, -0.09, "metal")
    # luz sobre la puerta
    g.caja(-0.45, 0.45, yb + 2.3, yb + 2.42, -0.22, 0.0, "franja")
    g.caja(-0.4, 0.4, yb + 2.29, yb + 2.31, -0.21, -0.02, "luz_ambar")
    g.ancla("luz", 0.0, yb + 2.1, -0.9, 1.0, 0.62, 0.3, 6.5)
    # ventanucos a los lados
    if m.W >= 4.0:
        for s in (-1, 1):
            g.placa(rect_redondo(s * 1.35, yb + 1.45, 0.42, 1.05, 0.12), 0.02, -0.05, "franja")
            g.placa(rect_redondo(s * 1.35, yb + 1.45, 0.3, 0.92, 0.08), -0.05, -0.062, "ventana")
    # escalon de rejilla y la boca (donde engancha la pasarela)
    g.caja(-0.9, 0.9, y0 - 0.12, y0 - 0.04, -0.85, 0.0, "rejilla")
    for x in (-0.8, 0.8):
        g.caja(x - 0.05, x + 0.05, -0.5, y0 - 0.12, -0.8, -0.7, "chasis")
    g.pop()
    g.ancla("puerta", 0.0, 0.0, zw - 0.9, 0)
    g.ancla("boca", 0.0, y0 - 0.04, zw - 0.85)


def techo_trastos(g, m, a, que=("respiradero", "escotilla", "antena", "baliza")):
    """Lo de encima de un modulo: respiradero con vaho, escotilla, antena de latiguillo, baliza ambar,
    caja de equipos y tuberias de cobre que bajan por la testa de atras."""
    W, y0, H, L = m.W, m.y0, m.H, m.L
    yt = y0 + H + 0.18
    if "respiradero" in que:
        z = a.uniform(-L / 2 + 1.2, -0.3)
        g.cil(0.65, yt - 0.1, z, 0.32, 0.3, 0.5, "gris_tec", lados=10)
        g.cil(0.65, yt + 0.4, z, 0.38, 0.38, 0.08, "franja", lados=10)
        for k in range(4):
            g.caja(0.65 - 0.28, 0.65 + 0.28, yt + 0.12 + k * 0.07, yt + 0.14 + k * 0.07, z - 0.31, z - 0.29, "franja")
        g.ancla("humo", 0.65, yt + 0.55, z)
    if "escotilla" in que:
        z = a.uniform(0.3, L / 2 - 1.0)
        g.caja(-0.95, -0.05, yt - 0.1, yt + 0.14, z - 0.5, z + 0.5, m.casco)
        g.caja(-0.9, -0.1, yt + 0.14, yt + 0.18, z - 0.45, z + 0.45, "gris_tec")
        g.caja(-0.55, -0.45, yt + 0.18, yt + 0.24, z - 0.3, z + 0.3, "metal")
    if "antena" in que:
        z = a.uniform(-0.5, L / 2 - 0.8)
        g.cil(-0.8, yt - 0.1, z, 0.06, 0.03, 1.9, "metal_osc", lados=5)
        g.cil(-0.8, yt + 1.75, z, 0.05, 0.05, 0.08, "luz_roja", lados=6)
    if "baliza" in que:
        z = -L / 2 + 0.9
        g.cil(0.0, yt - 0.12, z, 0.16, 0.16, 0.12, "franja", lados=8)
        g.cil(0.0, yt, z, 0.12, 0.1, 0.16, "luz_ambar", lados=8)
    if "equipo" in que:
        z = a.uniform(-L / 2 + 1.5, L / 2 - 1.5)
        g.caja(-1.0, 1.0, yt - 0.1, yt + 0.55, z - 0.6, z + 0.6, "casco_gris")
        for k in range(5):
            g.caja(-0.85 + k * 0.38, -0.65 + k * 0.38, yt + 0.1, yt + 0.45, z - 0.62, z - 0.6, "franja")
        g.caja(-1.05, 1.05, yt + 0.55, yt + 0.7, z - 0.65, z + 0.65, "nieve")
    # tuberias de cobre por la testa de atras, hasta el suelo
    if a.random() < 0.7:
        x = a.choice((-1, 1)) * (W / 2 - 0.55)
        zt = L / 2 + 0.12
        g.tubo((x, y0 + H - 0.6, zt), (x, -0.1, zt), 0.08, "cobre", lados=6)
        g.tubo((x, y0 + H - 0.6, zt), (x, y0 + H - 0.6, zt - 0.5), 0.08, "cobre", lados=6)
        g.cil(x, 0.6, zt, 0.12, 0.12, 0.1, "chasis", lados=6)


def rejilla_trasera(g, m):
    """Rejilla de ventilacion en la testa de atras (laminas 7 y 9)."""
    z = m.L / 2
    g.push(0, 0, z, 2)
    yb = m.y0 + 0.8
    g.placa(rect_redondo(0.0, yb + 0.55, 1.5, 1.1, 0.12), 0.02, -0.05, "franja")
    for k in range(7):
        y = yb + 0.12 + k * 0.14
        g.caja(-0.62, 0.62, y, y + 0.06, -0.08, -0.05, "gris_tec")
    g.pop()


def modulo(nombre, L, semilla, casco="casco", W=4.4, H=3.7, trastos=("respiradero", "escotilla", "antena", "baliza"),
           extra=None):
    g = G(semilla)
    a = g.azar
    m = Modulo(L, W, H, casco=casco)
    modulo_casco(g, m, semilla)
    techo_trastos(g, m, a, trastos)
    rejilla_trasera(g, m)
    # un deposito con cinchas o una caja de equipos al costado
    if a.random() < 0.6:
        s = a.choice((-1, 1))
        z = a.uniform(-L / 2 + 1.2, L / 2 - 1.2)
        deposito_cinchas(g, s * (W / 2 + 0.55), 0.0, z, 0.45, 1.4, giro=1)
    ventisquero(g, a.choice((-1, 1)) * (W / 2 + 0.2), a.uniform(-L / 3, L / 3), L * 0.6, 1.3, 0.55, math.pi / 2, semilla + 7)
    if extra:
        extra(g, m)
    g.ancla("cable", 0.0, m.y0 + m.H - 0.2, -L / 2)
    return g.objeto(nombre, (W + 1.6, L + 1.0), m.y0 + m.H + 0.4, bisel=0.12)


def deposito_cinchas(g, x, y, z, r, largo, giro=0, k="casco", solido=True):
    """Deposito cilindrico tumbado sobre dos cunas, con cinchas oscuras (laminas 4 y 8)."""
    g.push(x, y, z, giro)
    yc = r + 0.18
    g.tubo((-largo / 2, yc, 0.0), (largo / 2, yc, 0.0), r, k, lados=12)
    for s in (-1, 1):
        g.tubo((s * largo / 2, yc, 0.0), (s * (largo / 2 + 0.08), yc, 0.0), r * 0.85, k, lados=12)
        xx = s * largo * 0.3
        g.tubo((xx - 0.07, yc, 0.0), (xx + 0.07, yc, 0.0), r + 0.03, "cobre" if k == "casco" else "franja", lados=12)
        g.caja(xx - 0.12, xx + 0.12, 0.0, yc - r * 0.6, -r * 0.7, r * 0.7, "chasis")
    g.tubo((largo / 2 + 0.05, yc + r * 0.5, 0.0), (largo / 2 + 0.3, yc + r * 0.5, 0.0), 0.05, "chasis", lados=6)
    g.caja(-largo / 2 + 0.1, largo / 2 - 0.1, yc + r - 0.02, yc + r + 0.08, -r * 0.5, r * 0.5, "nieve")
    g.pop()
    if solido:
        hx, hz = rq(largo / 2 + 0.1, r, giro)
        g.solido(x - abs(hx), x + abs(hx), y, y + 2 * r + 0.2, z - abs(hz), z + abs(hz))


# ============================================================ la plataforma de aterrizaje

PAD_R = 18.0       # radio de la losa por donde se pisa (la nave cabe de sobra: radio de la pista 20)
PAD_BORDE = 1.6    # el escalon de alrededor


def pista():
    """Plataforma circular (laminas 3-7): losa oscura de chapa con juntas en anillo y en radio, el anillo
    naranja ENCENDIDO de toma en el centro, una corona blanca pintada, quemaduras de toberas, el
    escalon de borde claro con su chaflan y las balizas empotradas (anclas `baliza`). La cara de arriba
    esta a 0,12 m: la nave se posa en el suelo allanado y no se nota."""
    g = G(707)
    a = g.azar
    R = PAD_R
    n = 48
    circ = lambda r, n=n, y=None: [(math.cos(2 * math.pi * j / n) * r, math.sin(2 * math.pi * j / n) * r) for j in range(n)]
    # escalon de borde con chaflan hacia fuera (se pierde en la nieve) y la losa
    g.poligono(circ(R + 0.05), -0.3, 0.12, "pad")
    # el escalon: un anillo (con chaflan por fuera hasta perderse en la nieve)
    for j in range(n):
        t0, t1 = 2 * math.pi * j / n, 2 * math.pi * (j + 1) / n
        c0, s0, c1, s1 = math.cos(t0), math.sin(t0), math.cos(t1), math.sin(t1)
        r0, r1, r2 = R + 0.05, R + PAD_BORDE, R + PAD_BORDE + 0.9
        g.hexa([(c0 * r0, -0.3, s0 * r0), (c1 * r0, -0.3, s1 * r0), (c1 * r1, -0.3, s1 * r1), (c0 * r1, -0.3, s0 * r1),
                (c0 * r0, 0.22, s0 * r0), (c1 * r0, 0.22, s1 * r0), (c1 * r1, 0.22, s1 * r1), (c0 * r1, 0.22, s0 * r1)], "pad_borde")
        g.hexa([(c0 * r1, -0.3, s0 * r1), (c1 * r1, -0.3, s1 * r1), (c1 * r2, -0.3, s1 * r2), (c0 * r2, -0.3, s0 * r2),
                (c0 * r1, 0.22, s0 * r1), (c1 * r1, 0.22, s1 * r1), (c1 * r2, -0.05, s1 * r2), (c0 * r2, -0.05, s0 * r2)], "pad_borde")
    # junta entre losa y escalon
    for j in range(n):
        t0, t1 = 2 * math.pi * j / n, 2 * math.pi * (j + 1) / n
        r0, r1 = R + 0.05, R + 0.2
        g.poligono([(math.cos(t0) * r0, math.sin(t0) * r0), (math.cos(t1) * r0, math.sin(t1) * r0),
                    (math.cos(t1) * r1, math.sin(t1) * r1), (math.cos(t0) * r1, math.sin(t0) * r1)], 0.12, 0.225, "franja")

    def corona(R0, R1, y, k, n=48, paso=1.0, desde=0.0):
        for j in range(n):
            t0 = 2 * math.pi * (j + desde) / n
            t1 = t0 + 2 * math.pi / n * paso
            g.poligono([(math.cos(t0) * R0, math.sin(t0) * R0), (math.cos(t1) * R0, math.sin(t1) * R0),
                        (math.cos(t1) * R1, math.sin(t1) * R1), (math.cos(t0) * R1, math.sin(t0) * R1)], y, y + 0.012, k)

    # juntas de las planchas: anillos y radios oscuros
    for r in (4.5, 8.0, 12.0, 15.5):
        corona(r - 0.03, r + 0.03, 0.12, "franja", n=40)
    for j in range(16):
        t = 2 * math.pi * j / 16
        r0 = 4.5 if j % 2 else 8.0
        g.poligono([(math.cos(t) * r0 - math.sin(t) * 0.03, math.sin(t) * r0 + math.cos(t) * 0.03),
                    (math.cos(t) * R - math.sin(t) * 0.03, math.sin(t) * R + math.cos(t) * 0.03),
                    (math.cos(t) * R + math.sin(t) * 0.03, math.sin(t) * R - math.cos(t) * 0.03),
                    (math.cos(t) * r0 + math.sin(t) * 0.03, math.sin(t) * r0 - math.cos(t) * 0.03)], 0.12, 0.13, "franja")
    # remaches en los cruces
    for r in (8.0, 12.0, 15.5):
        for j in range(16):
            t = 2 * math.pi * (j + 0.5) / 16
            g.cil(math.cos(t) * r, 0.12, math.sin(t) * r, 0.06, 0.06, 0.02, "gris_tec", lados=6)
    # el anillo de toma encendido, con su canal oscuro, y la corona blanca de fuera
    corona(9.2, 9.75, 0.12, "franja", n=56)
    corona(9.3, 9.65, 0.124, "anillo", n=56)
    corona(15.9, 16.45, 0.12, "pintura_blanca", n=48)
    corona(16.9, 17.1, 0.12, "pintura_blanca", n=48, paso=0.55)
    # flechas de aproximacion naranjas (cuatro) y el numero de la plataforma
    for lado in range(4):
        g.push(0, 0, 0, lado)
        for k in range(3):
            z = -15.2 + k * 1.0
            g.poligono([(-1.3, z), (-1.3, z + 0.32), (0.0, z + 1.05), (1.3, z + 0.32), (1.3, z), (0.0, z + 0.74)], 0.12, 0.134, "naranja")
        g.pop()
    # balizas empotradas en el escalon (las enciende el cliente en corro) y luces fijas del anillo
    for j in range(24):
        t = 2 * math.pi * (j + 0.5) / 24
        x, z = math.cos(t) * (R + 0.8), math.sin(t) * (R + 0.8)
        g.cil(x, 0.2, z, 0.2, 0.18, 0.08, "franja", lados=8)
        g.cil(x, 0.26, z, 0.12, 0.1, 0.05, "luz_ambar" if j % 2 else "anillo", lados=8)
        if j % 2 == 0:
            g.ancla("baliza", x, 0.4, z)
    # nieve barrida contra el escalon (montoncitos sueltos)
    for j in range(14):
        t = a.uniform(0, 2 * math.pi)
        rr = R + PAD_BORDE + a.uniform(0.4, 1.2)
        peñasco_rot(g, math.cos(t) * rr, math.sin(t) * rr, a.uniform(0.8, 1.8), a.uniform(0.2, 0.4), a.uniform(0.5, 0.9),
                    t, 900 + j)
    return g.objeto("pn_pista", (2 * (R + PAD_BORDE + 1.0), 2 * (R + PAD_BORDE + 1.0)), 0.25, bisel=0.0)


# ============================================================ pasarela

def pasarela():
    """Tramo de pasarela de 3 m (en z) y 2,1 de ancho: suelo de rejilla sobre dos largueros, barandillas
    de tubo con nieve encima y carambanos, y patas con zapata (laminas 2, 8 y 10)."""
    g = G(611)
    a = g.azar
    L, W, y = 3.0, 2.1, 0.42
    for s in (-1, 1):
        g.caja(s * W / 2 - 0.14, s * W / 2, y - 0.2, y, -L / 2, L / 2, "chasis")
    # rejilla: marco y barrotes
    g.caja(-W / 2, W / 2, y - 0.04, y, -L / 2, -L / 2 + 0.06, "rejilla")
    g.caja(-W / 2, W / 2, y - 0.04, y, L / 2 - 0.06, L / 2, "rejilla")
    for k in range(13):
        x = -W / 2 + 0.12 + k * (W - 0.24) / 12
        g.caja(x - 0.02, x + 0.02, y - 0.05, y, -L / 2, L / 2, "rejilla")
    for k in range(10):
        z = -L / 2 + 0.15 + k * (L - 0.3) / 9
        g.caja(-W / 2, W / 2, y - 0.035, y - 0.005, z - 0.015, z + 0.015, "rejilla")
    g.solido(-W / 2, W / 2, 0.0, y, -L / 2, L / 2)
    # nieve pisada en franjas sobre la rejilla (a los lados, donde no se pisa)
    for s in (-1, 1):
        g.caja(s * W / 2 - s * 0.32 - 0.12, s * W / 2 - s * 0.32 + 0.12, y, y + 0.05, -L / 2 + 0.1, L / 2 - 0.1, "nieve")
    # barandillas
    for s in (-1, 1):
        x = s * (W / 2 - 0.05)
        for z in (-L / 2 + 0.08, L / 2 - 0.08):
            g.caja(x - 0.04, x + 0.04, y, y + 1.05, z - 0.04, z + 0.04, "chasis")
        g.caja(x - 0.03, x + 0.03, y, y + 1.05, -0.04, 0.04, "chasis")
        g.tubo((x, y + 1.05, -L / 2), (x, y + 1.05, L / 2), 0.04, "gris_tec", lados=6)
        g.tubo((x, y + 0.55, -L / 2), (x, y + 0.55, L / 2), 0.025, "gris_tec", lados=5)
        g.caja(x - 0.06, x + 0.06, y + 1.09, y + 1.15, -L / 2 + 0.05, L / 2 - 0.05, "nieve")
        carambanos(g, -L / 2 + 0.1, L / 2 - 0.1, y + 1.02, x, 6, 611 + s, 0.25, eje="z")
        g.solido(x - 0.05, x + 0.05, y, y + 1.1, -L / 2, L / 2)
    # patas
    for s in (-1, 1):
        x = s * (W / 2 - 0.07)
        g.caja(x - 0.06, x + 0.06, -0.8, y - 0.2, -0.06, 0.06, "chasis")
        g.caja(x - 0.18, x + 0.18, -0.05, 0.04, -0.18, 0.18, "chasis")
    return g.objeto("pn_pasarela", (W, L), y + 1.15, bisel=0.0)


# ============================================================ muelle y bahias

def ranura():
    """Hueco del muelle: cuadro amarillo pintado sobre una placa de rejilla y un pale de chapa (cara de
    arriba a 0,14, donde el juego apoya las cajas)."""
    g = G(613)
    g.caja(-1.0, 1.0, 0.0, 0.02, -1.0, 1.0, "rejilla")
    for (x0, x1, z0, z1) in ((-1.0, 1.0, -1.0, -0.88), (-1.0, 1.0, 0.88, 1.0), (-1.0, -0.88, -0.88, 0.88), (0.88, 1.0, -0.88, 0.88)):
        g.caja(x0, x1, 0.02, 0.03, z0, z1, "pintura")
    for x in (-0.55, 0.0, 0.55):
        g.caja(x - 0.06, x + 0.06, 0.02, 0.1, -0.6, 0.6, "chasis")
    for k in range(5):
        z = -0.6 + 0.12 + k * 0.24
        g.caja(-0.6, 0.6, 0.1, 0.14, z - 0.1, z + 0.1, "gris_tec")
    g.caja(-0.92, -0.6, 0.03, 0.08, 0.6, 0.92, "nieve")
    return g.objeto("pn_ranura", (2.0, 2.0), 0.14, bisel=0.0)


def bahia():
    """Bahia de entrega: rectangulo pintado de 4 x 4,6 con franja de peligro, flecha y el poste con la
    luz de estado (ancla `luzbahia`)."""
    g = G(614)
    W, D = 4.0, 4.6
    t = 0.14
    for (x0, x1, z0, z1) in ((-W / 2, W / 2, D / 2 - t, D / 2), (-W / 2, -W / 2 + t, -D / 2, D / 2), (W / 2 - t, W / 2, -D / 2, D / 2)):
        g.caja(x0, x1, 0.0, 0.012, z0, z1, "pintura")
    for k in range(8):
        x = -W / 2 + 0.2 + k * 0.45
        g.poligono([(x, -D / 2), (x + 0.22, -D / 2), (x + 0.5, -D / 2 + 0.35), (x + 0.28, -D / 2 + 0.35)], 0.0, 0.012, "pintura")
    g.poligono([(-0.25, -0.8), (-0.25, 0.3), (-0.6, 0.3), (0.0, 1.1), (0.6, 0.3), (0.25, 0.3), (0.25, -0.8)], 0.0, 0.013, "pintura_blanca")
    x, z = W / 2 + 0.25, -D / 2 + 0.3
    g.caja(x - 0.22, x + 0.22, 0.0, 0.15, z - 0.22, z + 0.22, "chasis")
    g.cil(x, 0.15, z, 0.08, 0.07, 2.3, "casco", lados=8, solido=True)
    g.caja(x - 0.18, x + 0.18, 2.3, 2.75, z - 0.18, z + 0.18, "franja")
    g.caja(x - 0.22, x + 0.22, 2.75, 2.82, z - 0.22, z + 0.22, "casco")
    g.caja(x - 0.2, x + 0.2, 2.82, 2.9, z - 0.2, z + 0.2, "nieve")
    g.ancla("luzbahia", x, 2.52, z)
    g.caja(x - 0.13, x + 0.13, 1.1, 1.45, z - 0.21, z - 0.05, "franja")
    g.caja(x - 0.1, x + 0.1, 1.15, 1.4, z - 0.22, z - 0.21, "pantalla")
    return g.objeto("pn_bahia", (W + 0.8, D), 2.9, bisel=0.0)


def pieza_digito(d):
    g = G(d)
    digito(g, d, 0.0, 0.0, 1.0, "pintura_blanca", 0.01)
    return g.objeto("pn_dig_%d" % d, (0.6, 1.0), 0.03, bisel=0.0)


# ============================================================ la terminal de contratos

def terminal():
    """Terminal de contratos: pedestal blanco de casco con franjas, consola inclinada (la pantalla mira
    a -Z), visera, calefactor con resplandor naranja al pie y un mastil con el cartel holografico verde
    visible por las dos caras."""
    g = G(621)
    g.caja(-1.2, 1.2, 0.0, 0.12, -0.7, 0.6, "rejilla")
    g.prisma(-1.0, 1.0, -0.42, 0.42, 0.12, 1.05, "casco", dentro=0.05)
    g.solido(-1.0, 1.0, 0.0, 1.05, -0.42, 0.42)
    for x in (-1.0, 1.0):
        g.caja(x - 0.08, x + 0.08, 0.12, 1.06, -0.46, 0.46, "franja")
    g.caja(-0.7, 0.7, 0.3, 0.42, -0.44, -0.4, "anillo")
    g.hexa([(-0.7, 1.05, -0.32), (0.7, 1.05, -0.32), (0.7, 1.05, 0.32), (-0.7, 1.05, 0.32),
            (-0.7, 1.4, 0.0), (0.7, 1.4, 0.0), (0.7, 1.62, 0.32), (-0.7, 1.62, 0.32)], "franja")
    g.hexa([(-0.6, 1.1, -0.28), (0.6, 1.1, -0.28), (0.6, 1.1, -0.255), (-0.6, 1.1, -0.255),
            (-0.6, 1.39, -0.03), (0.6, 1.39, -0.03), (0.6, 1.39, -0.005), (-0.6, 1.39, -0.005)], "pantalla")
    g.caja(-0.5, 0.2, 1.05, 1.09, -0.52, -0.34, "gris_tec")
    g.caja(0.3, 0.6, 1.05, 1.12, -0.52, -0.36, "luz_verde")
    # visera con nieve
    for s in (-1, 1):
        g.tubo((s * 1.0, 1.05, 0.35), (s * 1.0, 2.75, 0.35), 0.06, "chasis", lados=6)
    g.hexa([(-1.35, 2.72, 0.55), (1.35, 2.72, 0.55), (1.35, 2.48, -1.0), (-1.35, 2.48, -1.0),
            (-1.35, 2.82, 0.55), (1.35, 2.82, 0.55), (1.35, 2.58, -1.0), (-1.35, 2.58, -1.0)], "casco")
    g.hexa([(-1.3, 2.82, 0.5), (1.3, 2.82, 0.5), (1.3, 2.58, -0.95), (-1.3, 2.58, -0.95),
            (-1.25, 2.98, 0.45), (1.25, 2.98, 0.45), (1.25, 2.7, -0.9), (-1.25, 2.7, -0.9)], "nieve")
    g.caja(-1.35, 1.35, 2.35, 2.5, -1.03, -0.97, "franja")
    g.caja(-1.2, 1.2, 2.33, 2.36, -1.0, -0.92, "luz_ambar")
    carambanos(g, -1.25, 1.25, 2.35, -1.02, 9, 622, 0.35)
    # mastil y cartel holografico verde, por las dos caras
    g.cil(0.0, 0.0, 0.7, 0.1, 0.08, 4.7, "chasis", lados=8, solido=True)
    g.push(0.0, 4.1, 0.58, 0)
    for zz in ((-0.05, 0.05), (0.1, 0.16)):
        for (x0, x1, y0, y1) in ((-0.55, 0.55, 0.45, 0.55), (-0.55, 0.55, -0.55, -0.45), (-0.55, -0.45, -0.45, 0.45), (0.45, 0.55, -0.45, 0.45)):
            g.caja(x0, x1, y0, y1, zz[0], zz[1], "holo_verde")
        g.caja(-0.2, 0.2, -0.2, 0.2, zz[0] + 0.02, zz[1] - 0.02, "holo_verde")
    g.caja(-0.62, 0.62, -0.62, 0.62, 0.06, 0.1, "franja")
    g.pop()
    g.cil(0.0, 4.7, 0.7, 0.12, 0.1, 0.08, "luz_roja", lados=6)
    # calefactor al pie: rejilla con resplandor
    g.caja(-0.45, 0.45, 0.12, 0.3, 0.42, 0.62, "franja")
    g.caja(-0.4, 0.4, 0.15, 0.27, 0.62, 0.63, "luz_ambar")
    g.ancla("luz", 0.0, 3.0, -0.6, 0.4, 1.0, 0.7, 6.0)
    g.ancla("terminal", 0.0, 0.0, -1.0)
    g.ancla("mira", 0.0, 1.35, -0.1)
    return g.objeto("pn_terminal", (2.7, 1.8), 4.8, bisel=0.06)


# ============================================================ el almacen de recepcion

def almacen():
    """Almacen de recepcion: un hangar de casco (seccion de capsula grande, 22 m de largo en x y 10 de
    fondo) con franjas, cuatro portones de persiana numerados delante (las bahias), marquesina, nieve
    encima con carambanos, cartel encendido y respiraderos."""
    g = G(631)
    a = g.azar
    W, D, H = 22.0, 10.0, 7.0
    rr = 2.6
    # seccion en el plano (z, y), extruida en x: se escribe con un marco girado un cuarto
    perfil = perfil_capsula(D, H, rr, base=0.0, n=5)
    # el perfil se extruye en z; con lado 1 la z del marco es la x del almacen
    g.push(0, 0, 0, 1)
    g.placa(perfil, -W / 2 + 0.15, W / 2 - 0.15, "casco")
    tapa = perfil_capsula(D - 0.4, H - 0.2, rr - 0.2, base=0.2)
    g.placa(tapa, -W / 2, -W / 2 + 0.16, "casco")
    g.placa(tapa, W / 2 - 0.16, W / 2, "casco")
    for x in (-W / 2 + 0.25, -W / 2 + 7.4, 0.0 - 0.0, W / 2 - 7.4, W / 2 - 0.25):
        ext = abs(abs(x) - (W / 2 - 0.25)) < 0.01
        d = 0.12 if ext else 0.08
        g.placa(perfil_capsula(D + 2 * d, H + d, rr + d, base=-0.02), x - (0.25 if ext else 0.18), x + (0.25 if ext else 0.18), "franja")
    nieve_encima(g, perfil_capsula(D + 0.16, H + 0.08, rr + 0.08, base=0.0, n=5), -W / 2 + 0.1, W / 2 - 0.1, grueso=0.35, semilla=632)
    g.pop()
    g.solido(-W / 2, W / 2, 0.0, H, -D / 2, D / 2)
    zw = -D / 2
    # portones
    for k in range(4):
        x = (k - 1.5) * 4.6
        if abs(x) < 0.6:
            continue
        g.caja(x - 1.8, x + 1.8, 0.0, 3.6, zw - 0.02, zw + 0.3, "franja")
        g.caja(x - 1.65, x + 1.65, 0.0, 3.45, zw - 0.05, zw - 0.02, "gris_tec")
        for j in range(16):
            y = 0.12 + j * 0.205
            g.caja(x - 1.65, x + 1.65, y, y + 0.05, zw - 0.08, zw - 0.05, "casco_gris")
        g.caja(x - 1.95, x + 1.95, 3.6, 3.95, zw - 0.25, zw + 0.05, "franja")
        g.caja(x - 1.7, x + 1.7, 3.58, 3.61, zw - 0.24, zw - 0.05, "anillo")
        digito_pared(g, k + 1, x, 4.3, zw + 0.05, 0.45)
        g.caja(x - 0.35, x + 0.35, 3.98, 4.08, zw - 0.45, zw, "franja")
        g.caja(x - 0.3, x + 0.3, 3.96, 3.98, zw - 0.42, zw - 0.03, "luz_ambar")
        g.ancla("luz", x, 3.8, zw - 0.8, 1.0, 0.75, 0.45, 7.0)
        for s in (-1, 1):
            g.caja(x + s * 1.98 - 0.12, x + s * 1.98 + 0.12, 0.0, 1.0, zw - 0.35, zw, "naranja")
            for j in range(3):
                g.caja(x + s * 1.98 - 0.125, x + s * 1.98 + 0.125, 0.15 + j * 0.3, 0.27 + j * 0.3, zw - 0.36, zw - 0.34, "franja")
    # marquesina corrida con nieve
    g.hexa([(-W / 2 + 0.6, 4.75, zw), (W / 2 - 0.6, 4.75, zw), (W / 2 - 0.6, 4.5, zw - 2.2), (-W / 2 + 0.6, 4.5, zw - 2.2),
            (-W / 2 + 0.6, 4.87, zw), (W / 2 - 0.6, 4.87, zw), (W / 2 - 0.6, 4.62, zw - 2.2), (-W / 2 + 0.6, 4.62, zw - 2.2)], "casco_gris")
    g.hexa([(-W / 2 + 0.7, 4.87, zw - 0.05), (W / 2 - 0.7, 4.87, zw - 0.05), (W / 2 - 0.7, 4.62, zw - 2.15), (-W / 2 + 0.7, 4.62, zw - 2.15),
            (-W / 2 + 0.8, 5.05, zw - 0.1), (W / 2 - 0.8, 5.05, zw - 0.1), (W / 2 - 0.8, 4.75, zw - 2.1), (-W / 2 + 0.8, 4.75, zw - 2.1)], "nieve")
    for k in range(8):
        x = -W / 2 + 0.9 + k * (W - 1.8) / 7
        g.tubo((x, 4.75, zw), (x, 6.0, zw + 0.6), 0.06, "chasis", lados=5)
    carambanos(g, -W / 2 + 0.8, W / 2 - 0.8, 4.53, zw - 2.2, 30, 633, 0.5)
    # cartel encendido y puerta de personal en la testa de -X
    g.push(-W / 2, 0, 0, 3)
    g.caja(-1.6, 1.6, 4.6, 5.6, -0.3, 0.0, "franja")
    g.caja(-1.5, 1.5, 4.7, 5.5, -0.32, -0.3, "naranja")
    for k in range(3):
        g.caja(-1.2 + k * 0.9, -0.7 + k * 0.9, 4.85, 5.35, -0.34, -0.32, "luz_ambar")
    g.placa(rect_redondo(0.0, 1.15, 1.4, 2.3, 0.15), -0.1, -0.2, "franja")
    g.placa(rect_redondo(0.0, 1.13, 1.2, 2.1, 0.1), -0.2, -0.22, "gris_tec")
    g.caja(-0.3, 0.3, 1.4, 1.75, -0.23, -0.22, "ventana")
    g.caja(-0.6, 0.6, 2.45, 2.55, -0.45, -0.1, "luz_ambar")
    g.pop()
    g.ancla("puerta", -W / 2 - 0.9, 0.0, 0.0, 3)
    # respiraderos y conductos en el techo
    for x in (-6.0, 1.5, 7.0):
        g.cil(x, H - 0.3, 1.0, 0.45, 0.42, 0.9, "gris_tec", lados=10)
        g.cil(x, H + 0.6, 1.0, 0.52, 0.52, 0.1, "franja", lados=10)
        g.ancla("humo", x, H + 0.8, 1.0)
    # ventisqueros contra la fachada de atras y los costados
    ventisquero(g, -6.0, D / 2 + 0.3, 7.0, 1.6, 0.9, 0.0, 634)
    ventisquero(g, 5.0, D / 2 + 0.2, 6.0, 1.4, 0.7, 0.0, 635)
    ventisquero(g, W / 2 + 0.2, 1.5, 5.0, 1.4, 0.8, math.pi / 2, 636)
    return g.objeto("pn_almacen", (W + 1.0, D + 1.0), H + 0.6, bisel=0.15)


# ============================================================ cupulas y tuneles

CUP_R = 7.0        # radio de la cupula geodesica
CUP_ZOCALO = 0.9   # el anillo de casco sobre el que se apoya
TUN_R = 1.45       # radio del tunel de cristal (octogono)
TUN_Y = 1.55       # altura del eje del tunel


def _anillos_cupula(R, y0, cuentas, giro=0.0):
    """Puntos de una cupula de facetas triangulares: anillos de `cuentas` puntos en elevaciones
    repartidas, cada anillo desfasado medio paso (asi las caras salen triangulos, como un geodesico)."""
    nA = len(cuentas)
    anillos = []
    for i, n in enumerate(cuentas):
        el = (math.pi / 2) * i / (nA - 1)
        if n == 1:
            anillos.append([Vector((0.0, y0 + R, 0.0))])
            continue
        fase = giro + (math.pi / n) * (i % 2)
        anillos.append([Vector((math.cos(fase + 2 * math.pi * j / n) * R * math.cos(el), y0 + R * math.sin(el),
                                math.sin(fase + 2 * math.pi * j / n) * R * math.cos(el))) for j in range(n)])
    return anillos


def _cose(A, B):
    """Triangulos entre dos anillos de distinto numero de puntos (por angulo)."""
    if len(B) == 1:
        return [(A[j], A[(j + 1) % len(A)], B[0]) for j in range(len(A))]
    ang = lambda v: math.atan2(v.z, v.x) % (2 * math.pi)
    i = j = 0
    na, nb = len(A), len(B)
    # empezar por el de B mas cercano en angulo a A[0]
    j0 = min(range(nb), key=lambda k: abs(((ang(B[k]) - ang(A[0]) + math.pi) % (2 * math.pi)) - math.pi))
    tris = []
    while i < na or j < nb:
        a0, a1 = A[i % na], A[(i + 1) % na]
        b0, b1 = B[(j0 + j) % nb], B[(j0 + j + 1) % nb]
        ta = (ang(a1) - ang(A[0])) % (2 * math.pi) if i + 1 < na else 2 * math.pi
        tb = (ang(b1) - ang(A[0])) % (2 * math.pi) if j + 1 < nb else 2 * math.pi
        if (j >= nb) or (i < na and ta <= tb):
            tris.append((a0, a1, b0))
            i += 1
        else:
            tris.append((a0, b1, b0))
            j += 1
    return tris


def cupula_geo(nombre, k_cristal, semilla, interior="huerto", puertos=(0, 1, 2, 3)):
    """Cupula geodesica (lamina 1): facetas de cristal encendido (naranja, amarillo o azul) en una
    estructura de tubos claros, sobre un zocalo de casco con franja; la puerta en -Z con su
    esclusa, y las bocas (`puerto`) de los otros lados para los tuneles. Dentro, un huerto de
    invernadero o un laboratorio (se ve a traves del cristal)."""
    g = G(semilla)
    a = g.azar
    R, y0 = CUP_R, CUP_ZOCALO
    cuentas = [18, 18, 15, 10, 5, 1]
    an = _anillos_cupula(R, y0, cuentas, giro=a.uniform(0, 1))
    tris = []
    for i in range(len(an) - 1):
        tris += _cose(an[i], an[i + 1])
    centro = Vector((0.0, y0, 0.0))
    aristas = set()
    for (p, q, r) in tris:
        c = (p + q + r) / 3
        nrm = (c - centro).normalized()
        # facetas: el triangulo encogido hacia su centro (deja ver la estructura)
        f = 0.9
        pp, qq, rr_ = [c + (v - c) * f for v in (p, q, r)]
        # nada de cristal donde va una boca (la boca lo tapa)
        hueco = False
        for lado in puertos:
            dx, dz = rq(0.0, -1.0, lado)
            if c.y < y0 + 2.4 and (c.x * dx + c.z * dz) > R * 0.82 and abs(c.x * dz - c.z * dx) < 1.45:
                hueco = True
        if not hueco:
            prisma_tri(g, tuple(pp), tuple(qq), tuple(rr_), tuple(nrm), 0.04, k_cristal)
        for (u, v) in ((p, q), (q, r), (r, p)):
            key = tuple(sorted([(round(u.x, 3), round(u.y, 3), round(u.z, 3)), (round(v.x, 3), round(v.y, 3), round(v.z, 3))]))
            aristas.add(key)
    for (u, v) in aristas:
        g.tubo(u, v, 0.075, "blanco_tec", lados=4)
    # nodos de la estructura
    for ring in an:
        for v in ring:
            g.esfera(v.x, v.y, v.z, 0.13, "blanco_tec", lados=5, anillos=3)
    # nieve en el casquete (unas placas sobre las facetas de arriba)
    for (p, q, r) in tris:
        c = (p + q + r) / 3
        if c.y > y0 + R * 0.86 and a.random() < 0.8:
            nrm = (c - centro).normalized()
            prisma_tri(g, tuple(c + (p - c) * 0.95 + nrm * 0.1), tuple(c + (q - c) * 0.95 + nrm * 0.1), tuple(c + (r - c) * 0.95 + nrm * 0.1),
                       tuple(nrm), 0.08, "nieve")
    # zocalo: anillo de casco con franja negra y respiraderos
    n = 18
    for j in range(n):
        t0, t1 = 2 * math.pi * j / n, 2 * math.pi * (j + 1) / n
        for (r0, r1, ya, yb, k) in ((R - 0.3, R + 0.25, 0.0, y0, "casco"), (R + 0.25, R + 0.32, 0.25, 0.55, "franja"), (R - 0.3, R + 0.5, -0.4, 0.06, "chasis")):
            g.hexa([(math.cos(t0) * r0, ya, math.sin(t0) * r0), (math.cos(t1) * r0, ya, math.sin(t1) * r0),
                    (math.cos(t1) * r1, ya, math.sin(t1) * r1), (math.cos(t0) * r1, ya, math.sin(t0) * r1),
                    (math.cos(t0) * r0, yb, math.sin(t0) * r0), (math.cos(t1) * r0, yb, math.sin(t1) * r0),
                    (math.cos(t1) * r1, yb, math.sin(t1) * r1), (math.cos(t0) * r1, yb, math.sin(t0) * r1)], k)
    # el suelo de dentro
    g.poligono([(math.cos(2 * math.pi * j / 18) * (R - 0.3), math.sin(2 * math.pi * j / 18) * (R - 0.3)) for j in range(18)],
               0.0, y0 - 0.05, "hormigon_frio")
    if interior == "huerto":
        for k in range(-2, 3):
            x = k * 2.3
            l = math.sqrt(max(0.0, (R - 1.2) ** 2 - x * x)) * 2 - 1.0
            if l < 2:
                continue
            g.caja(x - 0.55, x + 0.55, y0 - 0.05, y0 + 0.5, -l / 2, l / 2, "cobre")
            g.caja(x - 0.5, x + 0.5, y0 + 0.5, y0 + 0.55, -l / 2 + 0.05, l / 2 - 0.05, "piel_osc")
            z = -l / 2 + 0.35
            while z < l / 2 - 0.3:
                h = a.uniform(0.35, 0.8)
                g.cil(x + a.uniform(-0.15, 0.15), y0 + 0.55, z, 0.28, 0.05, h, a.choice(("hoja", "hoja_clara", "hoja")), lados=5)
                z += a.uniform(0.45, 0.7)
            # lamparas de cultivo
            g.caja(x - 0.4, x + 0.4, y0 + 2.6, y0 + 2.7, -l / 2 + 0.3, l / 2 - 0.3, "franja")
            g.caja(x - 0.35, x + 0.35, y0 + 2.58, y0 + 2.6, -l / 2 + 0.35, l / 2 - 0.35, "luz_ambar")
        g.ancla("luz", 0.0, y0 + 3.5, 0.0, 1.0, 0.6, 0.3, 11.0)
    else:
        # laboratorio: mesas, un tanque luminoso en el centro y consolas
        g.cil(0.0, y0, 0.0, 0.9, 0.9, 0.3, "franja", lados=10)
        g.cil(0.0, y0 + 0.3, 0.0, 0.75, 0.75, 2.2, "cristal_azul", lados=10)
        g.cil(0.0, y0 + 2.5, 0.0, 0.9, 0.9, 0.3, "franja", lados=10)
        for j in range(6):
            t = 2 * math.pi * j / 6 + 0.3
            x, z = math.cos(t) * 4.2, math.sin(t) * 4.2
            g.push(x, y0, z, 0)
            g.caja(-0.9, 0.9, 0.0, 0.9, -0.4, 0.4, "casco")
            g.caja(-0.8, 0.8, 0.9, 1.25, -0.1, 0.05, "pantalla")
            g.pop()
        g.ancla("luz", 0.0, y0 + 3.5, 0.0, 0.5, 0.8, 1.0, 11.0)
    # bocas: collarin octogonal con franja; en -Z, la esclusa con su puerta
    for lado in (0, 1, 2, 3):
        g.push(0, 0, 0, lado)
        if lado == 0:
            # esclusa: un modulito con puerta
            z0, z1 = -R - 2.2, -R + 0.9
            perf = perfil_capsula(3.2, y0 + 2.9, 1.0, base=0.0)
            g.placa(perf, z0, z1, "casco")
            g.placa(perfil_capsula(3.4, y0 + 3.0, 1.1, base=-0.02), z0 + 0.12, z0 + 0.45, "franja")
            g.placa(perfil_capsula(3.0, y0 + 2.8, 0.9, base=0.1), z0 - 0.05, z0 + 0.12, "casco")
            g.placa(perfil_capsula(3.4, y0 + 3.0, 1.1, base=-0.02), z1 - 0.9, z1 - 0.55, "franja")
            g.push(0, 0, z0 - 0.05, 0)
            g.placa(rect_redondo(0.0, 1.15, 1.35, 2.15, 0.16), 0.0, -0.06, "franja")
            g.placa(rect_redondo(0.0, 1.13, 1.2, 2.0, 0.12), -0.06, -0.075, "anillo")
            g.placa(rect_redondo(0.0, 1.11, 1.06, 1.88, 0.1), -0.075, -0.09, "gris_tec")
            g.caja(-0.25, 0.25, 1.35, 1.7, -0.1, -0.088, "ventana")
            g.caja(-0.5, 0.5, 2.45, 2.55, -0.3, 0.0, "luz_ambar")
            g.pop()
            g.caja(-1.6, 1.6, y0 + 2.9 - 0.02, y0 + 3.1, z0 + 0.1, z1 - 0.3, "nieve")
            g.solido(-1.6, 1.6, 0.0, y0 + 2.9, z0, z1)
            g.ancla("puerta", 0.0, 0.0, z0 - 0.8, 0)
            g.ancla("luz", 0.0, 2.4, z0 - 1.0, 1.0, 0.62, 0.3, 6.0)
        elif lado in puertos:
            # collarin de la boca del tunel
            zc = -R - 0.35
            oc = [(math.cos(math.pi / 8 + j * math.pi / 4) * (TUN_R + 0.25), TUN_Y + math.sin(math.pi / 8 + j * math.pi / 4) * (TUN_R + 0.25)) for j in range(8)]
            g.placa(oc, zc - 0.25, -R + 1.4, "casco")
            oc2 = [(x * 1.08, TUN_Y + (y - TUN_Y) * 1.08) for (x, y) in oc]
            g.placa(oc2, zc - 0.3, zc + 0.05, "franja")
            g.ancla("puerto", 0.0, 0.0, zc - 0.3, lado)
        g.pop()
    g.solido(-R * 0.7, R * 0.7, 0.0, y0 + R * 0.8, -R * 0.7, R * 0.7)
    for ang in range(0, 360, 45):
        t = math.radians(ang + 22.5)
        ventisquero(g, math.cos(t) * (R + 0.7), math.sin(t) * (R + 0.7), 3.0, 1.2, 0.6, t + math.pi / 2, semilla + ang)
    return g.objeto(nombre, (2 * R + 2.4, 2 * R + 4.6), y0 + R + 0.2, bisel=0.0)


def tunel():
    """Tramo de tunel de 3 m (en z): tubo octogonal de cristal claro, cuadernas negras en los dos
    extremos, el suelo de rejilla con una tira de luz calida a cada lado (de noche se ven encendidos,
    como en la lamina 1), nieve sobre las cuadernas y dos patas."""
    g = G(651)
    L = 3.0
    oc = lambda r: [(math.cos(math.pi / 8 + j * math.pi / 4) * r, TUN_Y + math.sin(math.pi / 8 + j * math.pi / 4) * r) for j in range(8)]
    pts = oc(TUN_R)
    # cristal: ocho paneles (cada uno, una placa fina)
    for j in range(8):
        (x0, y0), (x1, y1) = pts[j], pts[(j + 1) % 8]
        if y0 < TUN_Y - 0.9 and y1 < TUN_Y - 0.9:
            continue
        n = Vector(((x0 + x1) / 2, (y0 + y1) / 2 - TUN_Y, 0.0)).normalized() * 0.04
        g.hexa([(x0, y0, -L / 2 + 0.15), (x1, y1, -L / 2 + 0.15), (x1, y1, L / 2 - 0.15), (x0, y0, L / 2 - 0.15),
                (x0 - n.x, y0 - n.y, -L / 2 + 0.15), (x1 - n.x, y1 - n.y, -L / 2 + 0.15), (x1 - n.x, y1 - n.y, L / 2 - 0.15), (x0 - n.x, y0 - n.y, L / 2 - 0.15)],
               "cristal_tunel")
    # cuadernas (en los dos extremos) y largueros entre paneles
    for z in (-L / 2 + 0.08, L / 2 - 0.08):
        fuera = oc(TUN_R + 0.16)
        dentro = oc(TUN_R - 0.06)
        for j in range(8):
            (a0, b0), (a1, b1) = fuera[j], fuera[(j + 1) % 8]
            (c0, d0), (c1, d1) = dentro[j], dentro[(j + 1) % 8]
            g.hexa([(c0, d0, z - 0.1), (c1, d1, z - 0.1), (a1, b1, z - 0.1), (a0, b0, z - 0.1),
                    (c0, d0, z + 0.1), (c1, d1, z + 0.1), (a1, b1, z + 0.1), (a0, b0, z + 0.1)], "franja")
    for j in range(8):
        x, y = pts[j]
        if y < TUN_Y - 0.9:
            continue
        g.caja(x - 0.04, x + 0.04, y - 0.04, y + 0.04, -L / 2, L / 2, "casco")
    # suelo y faldon inferior opaco
    g.caja(-TUN_R + 0.15, TUN_R - 0.15, TUN_Y - TUN_R * 0.92, TUN_Y - TUN_R * 0.92 + 0.08, -L / 2, L / 2, "rejilla")
    g.caja(-TUN_R + 0.05, TUN_R - 0.05, TUN_Y - TUN_R - 0.05, TUN_Y - TUN_R * 0.92, -L / 2 + 0.1, L / 2 - 0.1, "casco")
    for s in (-1, 1):
        x = s * (TUN_R - 0.3)
        g.caja(x - 0.06, x + 0.06, TUN_Y - TUN_R * 0.92 + 0.08, TUN_Y - TUN_R * 0.92 + 0.12, -L / 2 + 0.1, L / 2 - 0.1, "luz_ambar")
    # nieve sobre el tubo, sobre todo en las cuadernas
    g.caja(-0.7, 0.7, TUN_Y + TUN_R + 0.02, TUN_Y + TUN_R + 0.12, -L / 2 + 0.2, L / 2 - 0.2, "nieve")
    for z in (-L / 2 + 0.08, L / 2 - 0.08):
        g.caja(-0.75, 0.75, TUN_Y + TUN_R + 0.14, TUN_Y + TUN_R + 0.3, z - 0.16, z + 0.16, "nieve")
    carambanos(g, -L / 2 + 0.2, L / 2 - 0.2, TUN_Y + TUN_R * 0.5, TUN_R + 0.05, 4, 652, 0.25, eje="z")
    # patas (largas: el tramo se apoya aunque el suelo baje)
    for s in (-1, 1):
        g.caja(s * 0.9 - 0.08, s * 0.9 + 0.08, -1.2, TUN_Y - TUN_R, -0.08, 0.08, "chasis")
    g.solido(-TUN_R, TUN_R, 0.0, TUN_Y + TUN_R, -L / 2, L / 2)
    return g.objeto("pn_tunel", (2 * TUN_R + 0.3, L), TUN_Y + TUN_R + 0.3, bisel=0.0)


def cupula_oct(nombre, semilla, casco="casco", antena=True):
    """Cupula octogonal (laminas 3 y 11): ocho paños de casco con montantes negros, una ventana
    encendida en cada uno, el tejado de ocho faldones con su linterna, puerta en -Z, nieve encima."""
    g = G(semilla)
    a = g.azar
    R, H = 5.2, 2.8
    oc = lambda r: [(math.cos(math.pi / 8 + j * math.pi / 4) * r, math.sin(math.pi / 8 + j * math.pi / 4) * r) for j in range(8)]
    g.poligono(oc(R + 0.3), -0.4, 0.4, "chasis")
    g.poligono(oc(R), 0.4, 0.4 + H, casco)
    # faldones
    p0 = oc(R + 0.15)
    p1 = oc(R * 0.42)
    yA, yB = 0.4 + H, 0.4 + H + 2.4
    for j in range(8):
        (x0, z0), (x1, z1) = p0[j], p0[(j + 1) % 8]
        (u0, w0), (u1, w1) = p1[j], p1[(j + 1) % 8]
        g.hexa([(x0, yA, z0), (x1, yA, z1), (u1, yB, w1), (u0, yB, w0),
                (x0, yA + 0.2, z0), (x1, yA + 0.2, z1), (u1, yB + 0.2, w1), (u0, yB + 0.2, w0)], casco)
        # nieve sobre el faldon (no del todo hasta el borde)
        g.hexa([(x0 * 0.97, yA + 0.2, z0 * 0.97), (x1 * 0.97, yA + 0.2, z1 * 0.97), (u1, yB + 0.2, w1), (u0, yB + 0.2, w0),
                (x0 * 0.95, yA + 0.42, z0 * 0.95), (x1 * 0.95, yA + 0.42, z1 * 0.95), (u1 * 0.95, yB + 0.4, w1 * 0.95), (u0 * 0.95, yB + 0.4, w0 * 0.95)], "nieve")
    g.poligono(p1, yB, yB + 0.25, "franja")
    g.poligono(oc(R * 0.32), yB + 0.25, yB + 0.95, "casco")
    g.poligono(oc(R * 0.34), yB + 0.55, yB + 0.62, "luz_ambar")
    g.poligono(oc(R * 0.36), yB + 0.95, yB + 1.15, "nieve")
    # montantes, ventanas y la puerta
    pts = oc(R)
    for j in range(8):
        x, z = pts[j]
        g.caja(x - 0.22, x + 0.22, 0.4, 0.4 + H + 0.1, z - 0.22, z + 0.22, "franja")
    for j in range(8):
        ang = math.pi / 8 + j * math.pi / 4 + math.pi / 8
        # marco cuya cara es el paño j (mira hacia fuera)
        rr = R * math.cos(math.pi / 8)
        cx, cz = math.cos(ang) * rr, math.sin(ang) * rr
        nx, nz = math.cos(ang), math.sin(ang)
        tx, tz = -nz, nx
        es_puerta = abs(nx) < 0.3 and nz < 0
        if es_puerta:
            w, y0, y1, k = 1.25, 0.45, 2.55, "gris_tec"
        else:
            w, y0, y1, k = 1.5, 1.4, 2.4, "ventana" if a.random() < 0.85 else "cristal"
        for (dw, d0, d1, kk) in ((w / 2 + 0.14, 0.0, 0.07, "franja"), (w / 2, 0.07, 0.09, k)):
            yy0 = y0 - (0.14 if kk == "franja" else 0)
            yy1 = y1 + (0.14 if kk == "franja" else 0)
            g.hexa([(cx + tx * -dw + nx * d0, yy0, cz + tz * -dw + nz * d0), (cx + tx * dw + nx * d0, yy0, cz + tz * dw + nz * d0),
                    (cx + tx * dw + nx * d1, yy0, cz + tz * dw + nz * d1), (cx + tx * -dw + nx * d1, yy0, cz + tz * -dw + nz * d1),
                    (cx + tx * -dw + nx * d0, yy1, cz + tz * -dw + nz * d0), (cx + tx * dw + nx * d0, yy1, cz + tz * dw + nz * d0),
                    (cx + tx * dw + nx * d1, yy1, cz + tz * dw + nz * d1), (cx + tx * -dw + nx * d1, yy1, cz + tz * -dw + nz * d1)], kk)
        if es_puerta:
            g.ancla("puerta", cx + nx * 0.9, 0.0, cz + nz * 0.9, 0)
            g.ancla("luz", cx + nx * 1.0, 2.6, cz + nz * 1.0, 1.0, 0.62, 0.3, 6.0)
            # marquesina sobre la puerta
            g.hexa([(cx - 1.0, 2.85, cz), (cx + 1.0, 2.85, cz), (cx + 1.0, 2.7, cz - 0.9), (cx - 1.0, 2.7, cz - 0.9),
                    (cx - 1.0, 2.95, cz), (cx + 1.0, 2.95, cz), (cx + 1.0, 2.8, cz - 0.9), (cx - 1.0, 2.8, cz - 0.9)], "franja")
            g.caja(cx - 0.6, cx + 0.6, 2.68, 2.7, cz - 0.85, cz - 0.1, "luz_ambar")
            g.caja(cx - 0.9, cx + 0.9, 0.0, 0.42, cz - 1.1, cz, "rejilla")
    g.solido(-R * 0.92, R * 0.92, 0.0, 0.4 + H + 2.4, -R * 0.92, R * 0.92)
    if antena:
        g.cil(1.2, yB + 0.2, 0.8, 0.07, 0.04, 3.2, "chasis", lados=6)
        g.cil(1.2, yB + 3.3, 0.8, 0.07, 0.07, 0.12, "luz_roja", lados=6)
        plato(g, (-1.3, yB + 0.9, -0.4), (0.3, 0.7, -0.6), 0.75, 0.2, "casco")
        g.tubo((-1.3, yB + 0.2, -0.4), (-1.3, yB + 0.85, -0.4), 0.06, "chasis", lados=6)
    for ang in (0.5, 2.3, 4.0):
        ventisquero(g, math.cos(ang) * (R + 0.6), math.sin(ang) * (R + 0.6), 3.4, 1.3, 0.7, ang + math.pi / 2, semilla + int(ang * 10))
    g.ancla("humo", -1.5, yB + 1.0, 1.0)
    return g.objeto(nombre, (2 * R + 1.4, 2 * R + 2.4), yB + 1.2, bisel=0.1)


# ============================================================ naturaleza

def pino(nombre, semilla, alto, capas, ancho=1.0):
    """Pino nevado low-poly (laminas): pisos de cono facetado, cada uno nevado por encima (blanco) y con
    el borde de abajo verde oscuro, y el tronco que asoma."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, -0.3, 0.0, 0.22, 0.16, alto * 0.25, "tronco_osc", lados=6)
    y = alto * 0.15
    lados = a.choice((6, 7, 8))
    for k in range(capas):
        f = 1.0 - k / (capas + 0.6)
        r = (alto * 0.33) * f * ancho
        h = alto * (0.42 if k == 0 else 0.34) * (1.0 - k * 0.06)
        fase = a.uniform(0, 1)
        # falda verde (tronco de cono corto)
        g.cil(0.0, y, 0.0, r, r * 0.86, h * 0.14, "pino", lados=lados)
        # el cono nevado, apenas mas estrecho
        g.cil(0.0, y + h * 0.14, 0.0, r * 0.88, 0.02, h * 0.86, "nieve", lados=lados)
        # mechones verdes asomando entre la nieve
        for j in range(lados):
            if a.random() < 0.35:
                t = 2 * math.pi * (j + 0.5) / lados
                g.cil(math.cos(t) * r * 0.62, y + h * 0.18, math.sin(t) * r * 0.62, r * 0.18, 0.01, h * 0.3, "pino_claro", lados=4)
        y += h * (0.55 if k == 0 else 0.6)
    g.solido(-0.3, 0.3, 0.0, alto, -0.3, 0.3)
    return g.objeto(nombre, (alto * 0.66 * ancho, alto * 0.66 * ancho), y + 0.4, bisel=0.0)


def pino_redondo(nombre, semilla, alto):
    """El arbol de copa achatada y nevada de las laminas 3-6 (como una seta de nieve)."""
    g = G(semilla)
    a = g.azar
    g.tubo((0.0, 0.0, 0.0), (a.uniform(-0.3, 0.3), alto * 0.75, a.uniform(-0.3, 0.3)), 0.14, "tronco_osc", lados=5)
    for k in range(a.randint(2, 3)):
        cx, cz = a.uniform(-0.5, 0.5), a.uniform(-0.5, 0.5)
        r = a.uniform(0.9, 1.4)
        y = alto * a.uniform(0.6, 0.85)
        g.esfera(cx, y, cz, r, "pino", lados=7, anillos=4, achat=0.45)
        g.esfera(cx, y + r * 0.22, cz, r * 0.95, "nieve", lados=7, anillos=4, achat=0.4)
    g.solido(-0.25, 0.25, 0.0, alto * 0.7, -0.25, 0.25)
    return g.objeto(nombre, (2.8, 2.8), alto + 0.8, bisel=0.0)


def roca_hielo(nombre, semilla, sx, sy, sz, aplasta=0.0):
    """Roca de hielo enorme (las que respaldan la base en las laminas): bloques facetados azules con
    nieve encima, dos o tres juntos, con ventisqueros al pie."""
    g = G(semilla)
    a = g.azar
    peñasco_rot(g, 0.0, 0.0, sx, sy, sz, a.uniform(0, 6.28), semilla, k_techo="nieve", k_lado="roca_hielo", k_bajo="hielo_osc",
                sub=1, techo_desde=0.55, aplasta=aplasta, cy=sy * 0.18)
    for k in range(a.randint(1, 2)):
        t = a.uniform(0, 6.28)
        d = max(sx, sz) * a.uniform(0.6, 0.9)
        peñasco_rot(g, math.cos(t) * d, math.sin(t) * d, sx * a.uniform(0.35, 0.55), sy * a.uniform(0.4, 0.65), sz * a.uniform(0.35, 0.55),
                    a.uniform(0, 6.28), semilla + 11 + k, k_techo="nieve", k_lado="hielo", k_bajo="hielo_osc", sub=1, techo_desde=0.45,
                    cy=sy * 0.1)
    for k in range(3):
        t = a.uniform(0, 6.28)
        d = max(sx, sz) * 0.95
        ventisquero(g, math.cos(t) * d, math.sin(t) * d, sx * 0.8, sz * 0.4, sy * 0.15, t + math.pi / 2, semilla + 30 + k)
    r = max(sx, sz)
    g.solido(-r * 0.75, r * 0.75, 0.0, sy * 1.1, -r * 0.75, r * 0.75)
    return g.objeto(nombre, (2 * r * 1.3, 2 * r * 1.3), sy * 1.25, bisel=0.0)


def cristales(nombre, semilla, n, alto):
    """Racimo de cristales de hielo azul (prismas hexagonales con punta), algo encendidos."""
    g = G(semilla)
    a = g.azar
    for k in range(n):
        h = alto * a.uniform(0.45, 1.0)
        r = h * a.uniform(0.09, 0.14)
        t = a.uniform(0, 6.28)
        d = a.uniform(0.0, alto * 0.25)
        base = Vector((math.cos(t) * d, -0.05, math.sin(t) * d))
        inc = Vector((math.cos(t) * a.uniform(0.15, 0.6), 1.0, math.sin(t) * a.uniform(0.15, 0.6))).normalized()
        cuerpo = base + inc * h * 0.8
        punta = base + inc * h
        g.tubo(tuple(base), tuple(cuerpo), r, "cristal_hielo", lados=6, r1=r * 0.95)
        g.tubo(tuple(cuerpo), tuple(punta), r * 0.95, "cristal_hielo", lados=6, r1=0.005)
    ventisquero(g, 0.0, 0.0, alto * 0.7, alto * 0.6, 0.2, a.uniform(0, 3), semilla + 1)
    return g.objeto(nombre, (alto * 0.8, alto * 0.8), alto, bisel=0.0)


# ============================================================ atrezzo

taburete = _D["taburete"]
mesa_redonda = _D["mesa_redonda"]
botellas = _D["botellas"]
farol_colgado = _D["farol_colgado"]
barril = _D["barril"]
caja_madera = _D["caja_madera"]
cofre_tec = _D["cofre_tec"]


def farola_baja():
    """Baliza de camino (lamina 8): poste corto oscuro con su anillo ambar encendido y nieve encima."""
    g = G(721)
    g.cil(0.0, -0.1, 0.0, 0.14, 0.13, 0.75, "chasis", lados=8, solido=True)
    g.cil(0.0, 0.65, 0.0, 0.135, 0.135, 0.16, "luz_ambar", lados=8)
    g.cil(0.0, 0.81, 0.0, 0.17, 0.15, 0.1, "chasis", lados=8)
    g.cil(0.0, 0.91, 0.0, 0.15, 0.05, 0.09, "nieve", lados=8)
    g.cil(0.0, -0.05, 0.0, 0.3, 0.2, 0.15, "nieve", lados=7)
    return g.objeto("pn_farola_baja", (0.4, 0.4), 1.0, bisel=0.0)


def farola():
    """Farola de poste (lamina 2): mastil oscuro con brazo y cabeza de luz calida, caja de conexiones."""
    g = G(722)
    g.caja(-0.3, 0.3, 0.0, 0.25, -0.3, 0.3, "hormigon_frio")
    g.cil(0.0, 0.25, 0.0, 0.09, 0.07, 4.2, "chasis", lados=8, solido=True)
    g.tubo((0.0, 4.2, 0.0), (0.0, 4.35, -0.9), 0.06, "chasis", lados=6)
    g.caja(-0.22, 0.22, 4.15, 4.4, -1.25, -0.75, "chasis")
    g.caja(-0.18, 0.18, 4.13, 4.15, -1.2, -0.8, "luz_ambar")
    g.caja(-0.24, 0.24, 4.4, 4.5, -1.28, -0.72, "nieve")
    g.caja(-0.15, 0.15, 1.1, 1.5, 0.07, 0.25, "casco_gris")
    g.ancla("luz", 0.0, 3.9, -1.0, 1.0, 0.68, 0.35, 10.0)
    return g.objeto("pn_farola", (0.8, 1.6), 4.5, bisel=0.0)


def parabolica_grande():
    """Antena parabolica de suelo (lamina 11): pedestal de casco, horquilla y plato blanco inclinado."""
    g = G(723)
    g.caja(-1.1, 1.1, 0.0, 0.35, -1.1, 1.1, "hormigon_frio")
    g.cil(0.0, 0.35, 0.0, 0.7, 0.55, 1.6, "casco", lados=8, solido=True)
    g.cil(0.0, 1.95, 0.0, 0.62, 0.62, 0.12, "franja", lados=8)
    g.caja(-0.45, 0.45, 2.07, 2.6, -0.35, 0.35, "casco_gris")
    eje = (0.0, 0.62, -0.78)
    c = Vector((0.0, 3.2, 0.2))
    for s in (-1, 1):
        g.tubo((s * 0.4, 2.5, 0.0), (s * 0.4, 3.1, 0.25), 0.07, "chasis", lados=5)
    plato(g, tuple(c), eje, 2.0, 0.55, "casco", lados=20, anillos=5)
    e = Vector(eje).normalized()
    foco = c + e * 1.6
    for ang in (0.0, 2.1, 4.2):
        aux = Vector((math.cos(ang), 0.0, math.sin(ang)))
        borde = c + (aux - e * aux.dot(e)).normalized() * 1.85 + e * 0.5
        g.tubo(tuple(borde), tuple(foco), 0.035, "chasis", lados=4)
    g.cil(foco.x, foco.y - 0.12, foco.z, 0.13, 0.1, 0.28, "franja", lados=6)
    # nieve en el borde de arriba del plato
    g.esfera(c.x, c.y + 1.45, c.z + 0.9, 0.55, "nieve", lados=6, anillos=3, achat=0.35)
    g.cil(0.0, 0.3, 0.0, 1.3, 0.8, 0.25, "nieve", lados=8)
    return g.objeto("pn_parabolica", (4.2, 4.2), 5.4, bisel=0.0)


def torre_radio():
    """Torre de radio de celosia (lamina 11): tres patas, riostras, dos platos, antenas y la luz roja."""
    g = G(724)
    H = 11.0
    r0, r1 = 1.3, 0.35
    pts = [(math.cos(2 * math.pi * j / 3 + 0.5), math.sin(2 * math.pi * j / 3 + 0.5)) for j in range(3)]
    for (c, s) in pts:
        g.tubo((c * r0, 0.0, s * r0), (c * r1, H, s * r1), 0.08, "naranja", lados=5)
        g.caja(c * r0 - 0.3, c * r0 + 0.3, 0.0, 0.3, s * r0 - 0.3, s * r0 + 0.3, "hormigon_frio")
    n = 8
    for k in range(n):
        y0, y1 = H * k / n, H * (k + 1) / n
        ra, rb = r0 + (r1 - r0) * k / n, r0 + (r1 - r0) * (k + 1) / n
        for j in range(3):
            (c0, s0), (c1, s1) = pts[j], pts[(j + 1) % 3]
            g.tubo((c0 * ra, y0, s0 * ra), (c1 * rb, y1, s1 * rb), 0.03, "casco", lados=4)
            g.tubo((c0 * rb, y1, s0 * rb), (c1 * rb, y1, s1 * rb), 0.035, "casco", lados=4)
    # platillos y antenas
    for (y, ang, R) in ((6.5, 0.4, 0.7), (8.6, 2.6, 0.55)):
        c = Vector((math.cos(ang) * 0.75, y, math.sin(ang) * 0.75))
        eje = (math.cos(ang), 0.15, math.sin(ang))
        plato(g, tuple(c), eje, R, 0.18, "casco", lados=14, anillos=3)
    g.cil(0.0, H, 0.0, 0.05, 0.03, 2.5, "chasis", lados=5)
    g.cil(0.0, H + 2.5, 0.0, 0.1, 0.1, 0.15, "luz_roja", lados=6)
    for j in range(3):
        c, s = pts[j]
        g.caja(c * 0.8 - 0.15, c * 0.8 + 0.15, H * 0.55, H * 0.55 + 1.2, s * 0.8 - 0.1, s * 0.8 + 0.1, "casco_gris")
    g.solido(-1.0, 1.0, 0.0, H, -1.0, 1.0)
    g.caja(-1.6, 1.6, 0.0, 0.2, -1.6, 1.6, "nieve")
    return g.objeto("pn_torre_radio", (3.4, 3.4), H + 2.7, bisel=0.0)


def caja_tec(g, x, z, y=0.0, l=1.0, h=0.8, giro=0, k="casco", franja="naranja"):
    """Caja tecnica de casco con cantoneras oscuras, franja de color y nieve encima."""
    g.push(x, y, z, giro)
    s, d = l / 2, l * 0.35
    g.caja(-s, s, 0.0, h, -d, d, k)
    for (xa, xb) in ((-s - 0.02, -s + 0.1), (s - 0.1, s + 0.02)):
        g.caja(xa, xb, 0.0, h, -d - 0.02, d + 0.02, "franja")
    g.caja(-s + 0.1, s - 0.1, h * 0.55, h * 0.7, -d - 0.015, d + 0.015, franja)
    g.caja(-s + 0.05, s - 0.05, h, h + 0.08, -d + 0.03, d - 0.03, "nieve")
    g.pop()
    g.solido(x - s, x + s, y, y + h, z - s, z + s)


def p_cajas(nombre, semilla, n):
    g = G(semilla)
    a = g.azar
    puestas = []
    for k in range(n):
        for _ in range(12):
            l = a.choice((0.9, 1.1, 1.3))
            x, z = a.uniform(-1.0, 1.0), a.uniform(-0.8, 0.8)
            if all(abs(x - q[0]) > (l + q[2]) / 2 + 0.05 or abs(z - q[1]) > (l + q[2]) * 0.36 + 0.05 for q in puestas):
                kk = a.choice(("casco", "casco", "naranja", "casco_gris"))
                caja_tec(g, x, z, 0.0, l, a.uniform(0.6, 0.9), 0, kk, "franja" if kk == "naranja" else "naranja")
                puestas.append((x, z, l))
                break
    if n > 3:
        caja_tec(g, puestas[0][0], puestas[0][1], 0.92, 0.8, 0.55, 0, "casco_gris")
    return g.objeto(nombre, (3.0, 2.4), 1.6, bisel=0.0)


def p_bidones():
    g = G(731)
    a = g.azar
    for k in range(5):
        x, z = (k % 3 - 1) * 0.62 + a.uniform(-0.05, 0.05), (k // 3) * 0.62 - 0.3
        kk = a.choice(("naranja", "franja", "casco_azul"))
        g.cil(x, 0.0, z, 0.28, 0.28, 0.95, kk, lados=10)
        for y in (0.2, 0.75):
            g.cil(x, y, z, 0.295, 0.295, 0.05, "chasis", lados=10)
        g.cil(x, 0.95, z, 0.26, 0.2, 0.08, "nieve", lados=8)
    g.solido(-1.0, 1.0, 0.0, 1.0, -0.65, 0.65)
    return g.objeto("pn_bidones", (2.0, 1.4), 1.05, bisel=0.0)


def p_deposito():
    g = G(732)
    deposito_cinchas(g, 0.0, 0.0, 0.0, 0.7, 2.6, 0)
    return g.objeto("pn_deposito", (3.2, 1.6), 1.6, bisel=0.06)


def p_generador():
    """Grupo electrogeno / calefactor (lamina 11): armario de casco con rejillas, chimenea con vaho y
    un piloto verde."""
    g = G(733)
    g.caja(-1.1, 1.1, 0.0, 0.18, -0.75, 0.75, "chasis")
    g.caja(-1.0, 1.0, 0.18, 1.5, -0.65, 0.65, "casco", solido=True)
    for k in range(6):
        y = 0.4 + k * 0.15
        g.caja(-0.8, 0.2, y, y + 0.06, -0.68, -0.65, "franja")
    g.caja(0.35, 0.85, 0.45, 1.05, -0.69, -0.65, "rejilla")
    g.caja(0.45, 0.6, 1.2, 1.3, -0.68, -0.65, "luz_verde")
    g.caja(-1.0, 1.0, 1.5, 1.6, -0.65, 0.65, "franja")
    g.cil(-0.55, 1.6, 0.25, 0.14, 0.12, 0.9, "chasis", lados=8)
    g.cil(-0.55, 2.5, 0.25, 0.18, 0.18, 0.08, "franja", lados=8)
    g.ancla("humo", -0.55, 2.65, 0.25)
    g.caja(-0.95, 0.95, 1.6, 1.72, -0.6, 0.6, "nieve")
    g.tubo((1.0, 0.9, 0.0), (1.4, 0.9, 0.0), 0.06, "cobre", lados=6)
    g.tubo((1.4, 0.9, 0.0), (1.4, -0.1, 0.0), 0.06, "cobre", lados=6)
    return g.objeto("pn_generador", (2.6, 1.6), 2.7, bisel=0.05)


def p_contenedor():
    g = G(734)
    a = g.azar
    L, W, H = 6.0, 2.4, 2.5
    k = a.choice(("naranja",))
    g.caja(-L / 2, L / 2, 0.0, H, -W / 2, W / 2, k, solido=True)
    for j in range(25):
        x = -L / 2 + 0.2 + j * (L - 0.4) / 24
        for s in (-1, 1):
            g.caja(x - 0.05, x + 0.05, 0.15, H - 0.15, s * W / 2 - 0.04, s * W / 2 + 0.04, k)
    for (x0, x1) in ((-L / 2 - 0.02, -L / 2 + 0.15), (L / 2 - 0.15, L / 2 + 0.02)):
        g.caja(x0, x1, 0.0, H, -W / 2 - 0.03, W / 2 + 0.03, "franja")
    g.caja(-L / 2, L / 2, H - 0.12, H, -W / 2 - 0.03, W / 2 + 0.03, "franja")
    g.caja(-L / 2 + 0.1, L / 2 - 0.1, H, H + 0.22, -W / 2 + 0.08, W / 2 - 0.08, "nieve")
    g.caja(-1.2, 1.2, 1.0, 1.5, -W / 2 - 0.06, -W / 2 - 0.04, "casco")
    ventisquero(g, 0.0, -W / 2 - 0.2, L * 0.7, 0.8, 0.45, 0.0, 735)
    return g.objeto("pn_contenedor", (L + 0.4, W + 0.8), H + 0.25, bisel=0.0)


def p_tanques():
    """Tanques verticales de combustible (deposito): tres cilindros con cinchas, escalerilla y nieve."""
    g = G(736)
    for (x, z, r, h) in ((-1.9, 0.0, 1.2, 5.0), (1.0, -0.6, 1.0, 4.2), (1.2, 1.9, 0.8, 3.4)):
        g.cil(x, 0.0, z, r + 0.15, r + 0.15, 0.3, "hormigon_frio", lados=12)
        g.cil(x, 0.3, z, r, r, h, "casco", lados=14, solido=True)
        for y in (h * 0.3, h * 0.7):
            g.cil(x, y, z, r + 0.03, r + 0.03, 0.18, "franja", lados=14)
        g.cil(x, 0.3 + h, z, r, r * 0.4, 0.45, "casco", lados=14)
        g.cil(x, 0.3 + h, z, r * 0.95, r * 0.35, 0.6, "nieve", lados=14)
        for k in range(int(h / 0.35)):
            y = 0.5 + k * 0.35
            g.caja(x + r + 0.05, x + r + 0.08, y, y + 0.04, z - 0.25, z + 0.25, "chasis")
        for s in (-1, 1):
            g.caja(x + r + 0.04, x + r + 0.08, 0.3, h + 0.3, z + s * 0.25 - 0.02, z + s * 0.25 + 0.02, "chasis")
    g.tubo((-1.9 + 1.2, 0.8, 0.0), (1.0 - 1.0, 0.8, -0.6), 0.12, "cobre", lados=6)
    g.tubo((1.0, 0.8, -0.6 + 1.0), (1.2, 0.8, 1.9 - 0.8), 0.1, "cobre", lados=6)
    return g.objeto("pn_tanques", (5.4, 5.2), 6.0, bisel=0.0)


def p_paneles():
    """Fila de paneles solares en bastidor inclinado, con la nieve resbalando."""
    g = G(737)
    for j in range(4):
        x = (j - 1.5) * 1.5
        for s in (-1, 1):
            g.caja(x + s * 0.55 - 0.04, x + s * 0.55 + 0.04, 0.0, 1.3, 0.2, 0.28, "chasis")
            g.caja(x + s * 0.55 - 0.04, x + s * 0.55 + 0.04, 0.0, 0.7, -0.5, -0.42, "chasis")
        g.hexa([(x - 0.7, 0.75, -0.75), (x + 0.7, 0.75, -0.75), (x + 0.7, 1.45, 0.45), (x - 0.7, 1.45, 0.45),
                (x - 0.7, 0.8, -0.78), (x + 0.7, 0.8, -0.78), (x + 0.7, 1.5, 0.42), (x - 0.7, 1.5, 0.42)], "panel_solar")
        g.hexa([(x - 0.68, 1.3, 0.2), (x + 0.68, 1.3, 0.2), (x + 0.68, 1.47, 0.46), (x - 0.68, 1.47, 0.46),
                (x - 0.66, 1.4, 0.18), (x + 0.66, 1.4, 0.18), (x + 0.66, 1.56, 0.44), (x - 0.66, 1.56, 0.44)], "nieve")
    g.solido(-3.0, 3.0, 0.0, 1.5, -0.8, 0.5)
    return g.objeto("pn_paneles", (6.2, 1.6), 1.6, bisel=0.0)


def p_mastil():
    """Mastil meteorologico: tubo con anemometro, veleta, sensores y vientos."""
    g = G(738)
    g.caja(-0.4, 0.4, 0.0, 0.2, -0.4, 0.4, "hormigon_frio")
    g.cil(0.0, 0.2, 0.0, 0.08, 0.06, 7.0, "casco", lados=6, solido=True)
    for k in range(7):
        g.cil(0.0, 0.6 + k * 0.95, 0.0, 0.09, 0.09, 0.08, "naranja", lados=6)
    g.tubo((0.0, 7.0, 0.0), (0.6, 7.0, 0.0), 0.03, "chasis", lados=4)
    for k in range(3):
        t = 2 * math.pi * k / 3
        g.tubo((0.6, 7.15, 0.0), (0.6 + math.cos(t) * 0.35, 7.15, math.sin(t) * 0.35), 0.02, "chasis", lados=4)
        g.esfera(0.6 + math.cos(t) * 0.35, 7.15, math.sin(t) * 0.35, 0.08, "casco", lados=6, anillos=3)
    g.caja(-0.25, 0.25, 4.5, 4.9, 0.08, 0.3, "casco_gris")
    g.caja(-0.2, 0.2, 2.0, 2.6, -0.3, -0.08, "casco_gris")
    g.cil(0.0, 7.2, 0.0, 0.07, 0.07, 0.1, "luz_roja", lados=6)
    for k in range(3):
        t = 2 * math.pi * k / 3 + 0.4
        g.tubo((0.0, 5.0, 0.0), (math.cos(t) * 2.4, 0.0, math.sin(t) * 2.4), 0.01, "chasis", lados=3)
    return g.objeto("pn_mastil", (1.0, 1.0), 7.3, bisel=0.0)


def p_grua():
    """Grua de carga del puerto: torre de celosia naranja, pluma, contrapeso y gancho con una caja."""
    g = G(739)
    H = 9.0
    g.caja(-1.4, 1.4, 0.0, 0.4, -1.4, 1.4, "hormigon_frio")
    for (x, z) in ((-0.6, -0.6), (0.6, -0.6), (0.6, 0.6), (-0.6, 0.6)):
        g.caja(x - 0.08, x + 0.08, 0.4, H, z - 0.08, z + 0.08, "naranja")
    for k in range(9):
        y = 0.4 + k * (H - 0.4) / 9
        for lado in range(4):
            g.push(0, 0, 0, lado)
            g.tubo((-0.6, y, -0.6), (0.6, y + (H - 0.4) / 9, -0.6), 0.03, "naranja", lados=4)
            g.pop()
    g.caja(-0.9, 0.9, H, H + 1.3, -0.9, 0.9, "casco")
    g.caja(-0.8, 0.8, H + 0.4, H + 1.0, -0.92, -0.9, "ventana")
    g.caja(-0.3, 0.3, H + 0.2, H + 0.6, -0.6, -8.5, "naranja")
    g.caja(-0.6, 0.6, H, H + 1.0, 0.9, 3.0, "hormigon_frio")
    g.caja(-0.95, 0.95, H + 1.3, H + 1.5, -0.95, 0.95, "nieve")
    g.tubo((0.0, H + 0.2, -7.8), (0.0, H - 3.0, -7.8), 0.02, "chasis", lados=4)
    caja_tec(g, 0.0, -7.8, H - 4.1, 1.2, 0.9, 0, "naranja", "franja")
    g.solido(-1.4, 1.4, 0.0, H + 1.5, -1.4, 1.4)
    return g.objeto("pn_grua", (3.0, 3.0), H + 1.5, bisel=0.0)


# ============================================================ vehiculos
# Se escriben con la parte de delante hacia -Z. Los perfiles laterales se dibujan con placa() en un
# marco girado un cuarto (lado 1): ahi la x del marco es la z del vehiculo y la z del marco, -x.


def _perfil_lateral(g, pts, x0, x1, k):
    """Prisma de perfil lateral (pts: (z, y) del vehiculo) entre x0 y x1 (ancho)."""
    g.push(0, 0, 0, 1)
    g.placa(pts, -x1, -x0, k)
    g.pop()


def _obround(z0, z1, yc, r, n=6):
    """Contorno (z, y) de una oruga: dos semicirculos de radio r unidos (como una pista de atletismo)."""
    pts = []
    for i in range(n + 1):
        a = -math.pi / 2 + math.pi * i / n
        pts.append((z1 + math.cos(a) * r, yc + math.sin(a) * r))
    for i in range(n + 1):
        a = math.pi / 2 + math.pi * i / n
        pts.append((z0 + math.cos(a) * r, yc + math.sin(a) * r))
    return pts


def rueda(g, x, y, z, r, ancho, lado, k_llanta="gris_tec", k_tapa="naranja", tacos=12):
    """Rueda de neumatico gordo con tacos, llanta, tapacubos de color y tuercas (eje en x; `lado`
    -1/+1 dice hacia donde mira la cara buena)."""
    xa, xb = x - ancho / 2, x + ancho / 2
    g.tubo((xa, y, z), (xb, y, z), r * 0.93, "franja", lados=14)
    # tacos alrededor
    for j in range(tacos):
        t = 2 * math.pi * (j + 0.5 * (j % 2)) / tacos
        cy, cz = y + math.sin(t) * r * 0.95, z + math.cos(t) * r * 0.95
        dy, dz = math.sin(t) * r * 0.08, math.cos(t) * r * 0.08
        ty, tz = math.cos(t) * r * 0.12, -math.sin(t) * r * 0.12
        x0, x1 = (xa + 0.02, x) if j % 2 else (x, xb - 0.02)
        g.hexa([(x0, cy - ty - dy, cz - tz - dz), (x1, cy - ty - dy, cz - tz - dz), (x1, cy + ty - dy, cz + tz - dz), (x0, cy + ty - dy, cz + tz - dz),
                (x0, cy - ty + dy, cz - tz + dz), (x1, cy - ty + dy, cz - tz + dz), (x1, cy + ty + dy, cz + tz + dz), (x0, cy + ty + dy, cz + tz + dz)], "franja")
    # llanta, tapacubos y tuercas en la cara de fuera
    xf = xb if lado > 0 else xa
    s = 1 if lado > 0 else -1
    g.tubo((xf - s * 0.02, y, z), (xf + s * 0.02, y, z), r * 0.6, k_llanta, lados=12)
    g.tubo((xf + s * 0.02, y, z), (xf + s * 0.06, y, z), r * 0.28, k_tapa, lados=8)
    for j in range(5):
        t = 2 * math.pi * j / 5
        g.tubo((xf + s * 0.02, y + math.sin(t) * r * 0.42, z + math.cos(t) * r * 0.42),
               (xf + s * 0.045, y + math.sin(t) * r * 0.42, z + math.cos(t) * r * 0.42), r * 0.05, "chasis", lados=5)
    # nieve pegada abajo del neumatico
    g.tubo((xa + 0.03, y - r * 0.55, z), (xb - 0.03, y - r * 0.55, z), r * 0.42, "nieve", lados=6)


def faro(g, x, y, z, r=0.12, k="luz_ambar"):
    """Faro redondo mirando a -Z: aro oscuro y cristal encendido."""
    g.tubo((x, y, z + 0.08), (x, y, z - 0.02), r * 1.25, "franja", lados=10)
    g.tubo((x, y, z - 0.02), (x, y, z - 0.035), r, k, lados=10)


def retrovisor(g, x, y, z, s):
    g.tubo((x, y, z), (x + s * 0.28, y + 0.12, z - 0.05), 0.02, "chasis", lados=4)
    g.caja(x + s * 0.28 - 0.04, x + s * 0.28 + 0.04, y + 0.02, y + 0.26, z - 0.14, z + 0.0, "franja")
    g.caja(x + s * 0.28 - 0.045, x + s * 0.28 + 0.045, y + 0.04, y + 0.24, z - 0.145, z - 0.14, "cristal_cabina")


def rover(g, x, z, giro):
    """Rover de seis ruedas (lamina 11): ruedas gordas con tacos y llanta naranja en brazos de
    suspension, chasis oscuro, carroceria blanca de cuña con franjas naranjas, cupula de cristal sobre
    la cabina, jaula, barra de faros, mastil de sensores con una parabolica, cofres laterales y
    guardabarros."""
    g.push(x, 0, z, giro)
    R = 0.42
    for s in (-1, 1):
        for zz in (-1.15, 0.0, 1.15):
            xr = s * 1.08
            rueda(g, xr, R, zz, R, 0.34, s)
            # brazo de suspension y amortiguador
            g.tubo((s * 0.6, 0.62, zz - 0.15), (xr - s * 0.17, R, zz), 0.05, "chasis", lados=5)
            g.tubo((s * 0.6, 0.62, zz + 0.15), (xr - s * 0.17, R, zz), 0.05, "chasis", lados=5)
            g.tubo((s * 0.55, 0.95, zz), (xr - s * 0.2, R + 0.12, zz), 0.045, "naranja", lados=6)
        # guardabarros sobre cada rueda
        for zz in (-1.15, 0.0, 1.15):
            g.hexa([(s * 0.86, 0.95, zz - 0.5), (s * 1.3, 0.95, zz - 0.5), (s * 1.3, 0.95, zz + 0.5), (s * 0.86, 0.95, zz + 0.5),
                    (s * 0.86, 1.0, zz - 0.42), (s * 1.3, 1.0, zz - 0.42), (s * 1.3, 1.0, zz + 0.42), (s * 0.86, 1.0, zz + 0.42)], "casco_gris")
    # chasis y bajos
    g.caja(-0.62, 0.62, 0.48, 0.82, -1.65, 1.65, "chasis")
    g.caja(-0.4, 0.4, 0.4, 0.5, -1.4, 1.4, "chasis")
    # carroceria en cuña (perfil lateral)
    cuerpo = [(-1.85, 0.82), (1.7, 0.82), (1.75, 1.32), (0.55, 1.42), (-1.2, 1.35), (-1.85, 1.08)]
    _perfil_lateral(g, cuerpo, -0.85, 0.85, "casco")
    _perfil_lateral(g, [(-1.84, 1.0), (1.72, 1.0), (1.73, 1.1), (-1.83, 1.1)], -0.87, 0.87, "naranja")
    # cupula de cristal de la cabina, con su aro
    g.esfera(0.0, 1.38, -0.4, 0.78, "cristal_cabina", lados=12, anillos=6, achat=0.75)
    g.cil(0.0, 1.32, -0.4, 0.86, 0.84, 0.1, "franja", lados=14)
    # jaula
    for s in (-1, 1):
        g.tubo((s * 0.8, 1.38, 0.35), (s * 0.65, 2.05, 0.25), 0.04, "chasis", lados=5)
        g.tubo((s * 0.8, 1.38, -1.25), (s * 0.6, 1.95, -0.95), 0.04, "chasis", lados=5)
        g.tubo((s * 0.6, 1.95, -0.95), (s * 0.65, 2.05, 0.25), 0.04, "chasis", lados=5)
    g.tubo((-0.65, 2.05, 0.25), (0.65, 2.05, 0.25), 0.04, "chasis", lados=5)
    g.tubo((-0.6, 1.95, -0.95), (0.6, 1.95, -0.95), 0.04, "chasis", lados=5)
    g.caja(-0.55, 0.55, 1.97, 2.06, -1.0, -0.88, "franja")
    for xl in (-0.36, 0.0, 0.36):
        g.caja(xl - 0.12, xl + 0.12, 1.975, 2.055, -1.005, -1.0, "luz_ambar")
    # morro: faros, defensa
    for s in (-1, 1):
        faro(g, s * 0.55, 1.08, -1.8, 0.1)
    g.caja(-0.8, 0.8, 0.6, 0.78, -1.95, -1.82, "franja")
    # trasera: mastil de sensores con parabolica, cofres, pilotos
    g.caja(-0.75, 0.75, 1.32, 1.82, 0.7, 1.65, "casco_gris")
    for k2 in range(4):
        g.caja(-0.7 + k2 * 0.37, -0.42 + k2 * 0.37, 1.45, 1.7, 1.651, 1.66, "franja")
    g.caja(-0.7, 0.7, 1.82, 1.9, 0.75, 1.6, "nieve")
    g.cil(0.45, 1.82, 1.2, 0.05, 0.04, 1.1, "chasis", lados=5)
    plato(g, (0.45, 2.95, 1.2), (0.2, 0.6, -0.75), 0.32, 0.09, "casco", lados=12, anillos=3)
    g.cil(-0.45, 1.82, 1.4, 0.025, 0.012, 1.4, "chasis", lados=4)
    for s in (-1, 1):
        g.caja(s * 0.6 - 0.1, s * 0.6 + 0.1, 1.15, 1.28, 1.7, 1.74, "luz_roja")
        g.caja(s * 0.86 - 0.02, s * 0.86 + 0.06, 0.95, 1.25, -0.6, 0.4, "casco_gris")
    g.pop()
    hx, hz = rq(1.35, 2.0, giro)
    g.solido(x - abs(hx), x + abs(hx), 0.0, 2.1, z - abs(hz), z + abs(hz))


def _loft(g, anillos, color, tapas=True):
    """Superficie facetada entre anillos [(z, [(x, y), ...])] con el mismo numero de puntos (convexos,
    en el mismo sentido). `color(n, c)` da el material de cada cara por su normal y su centro."""
    p = g.p
    base = []
    for (z, pts) in anillos:
        b = len(p.v)
        for (x, y) in pts:
            p.v.append(g._v(x, y, z))
        base.append(b)
    n = len(anillos[0][1])
    centro = Vector((0.0, sum(y for (_, pts) in anillos for (_, y) in pts) / (n * len(anillos)),
                     sum(z for (z, _) in anillos) / len(anillos)))
    for i in range(len(anillos) - 1):
        za, pa = anillos[i]
        zb, pb_ = anillos[i + 1]
        for j in range(n):
            j2 = (j + 1) % n
            q = [Vector((pa[j][0], pa[j][1], za)), Vector((pa[j2][0], pa[j2][1], za)),
                 Vector((pb_[j2][0], pb_[j2][1], zb)), Vector((pb_[j][0], pb_[j][1], zb))]
            c = (q[0] + q[1] + q[2] + q[3]) / 4
            nn = (q[1] - q[0]).cross(q[3] - q[0])
            if nn.length < 1e-9:
                nn = (q[2] - q[1]).cross(q[0] - q[1])
            nn = nn.normalized() if nn.length > 1e-9 else Vector((0, 1, 0))
            if nn.dot(c - centro) < 0:
                nn = -nn
            k = color(nn, c)
            p.f.append(([base[i] + j, base[i] + j2, base[i + 1] + j2, base[i + 1] + j], g.i(k)))
    if tapas:
        for (idx, (z, pts)) in ((0, anillos[0]), (len(anillos) - 1, anillos[-1])):
            k = color(Vector((0, 0, -1 if idx == 0 else 1)), Vector((0, sum(y for _, y in pts) / n, z)))
            p.f.append(([base[idx] + j for j in range(n)], g.i(k)))


def _contorno_redondo(pts, r, n=3):
    """Redondea las esquinas de un poligono convexo (x, y) con arcos de radio r."""
    out = []
    m = len(pts)
    for i in range(m):
        a, b, c = Vector(pts[i - 1]), Vector(pts[i]), Vector(pts[(i + 1) % m])
        u, v = (a - b).normalized(), (c - b).normalized()
        ang = math.acos(max(-1.0, min(1.0, u.dot(v))))
        d = r / math.tan(ang / 2)
        p0, p1 = b + u * d, b + v * d
        bis = (u + v).normalized()
        cc = b + bis * (r / math.sin(ang / 2))
        a0 = math.atan2(p0.y - cc.y, p0.x - cc.x)
        a1 = math.atan2(p1.y - cc.y, p1.x - cc.x)
        da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
        for k in range(n + 1):
            t = a0 + da * k / n
            out.append((cc.x + math.cos(t) * r, cc.y + math.sin(t) * r))
    return out


def pod_oruga(g, x, z, s, k="naranja"):
    """Una de las cuatro orugas triangulares del explorador (lamina): banda de goma con tacos, bastidor
    triangular naranja por fuera con sus ruedas en las esquinas y dos rodillos abajo, buje gris."""
    tri = _contorno_redondo([(z - 0.95, 0.28), (z + 0.95, 0.28), (z, 1.25)], 0.27, 4)
    xa, xb = x - 0.26, x + 0.26
    _perfil_lateral(g, tri, xa, xb, "franja")
    # tacos repartidos por el contorno
    per = []
    for i in range(len(tri)):
        a, b = Vector(tri[i]), Vector(tri[(i + 1) % len(tri)])
        per.append((a, b, (b - a).length))
    tot = sum(l for _, _, l in per)
    paso = tot / 34
    d = 0.0
    for (a, b, l) in per:
        while d < l:
            q = a + (b - a) * (d / l)
            t = (b - a).normalized()
            nrm = Vector((t.y, -t.x))
            c0 = q
            c1 = q + nrm * 0.07
            hz = t * 0.06
            g.hexa([(xa - 0.01, c0.y - hz.y, c0.x - hz.x), (xb + 0.01, c0.y - hz.y, c0.x - hz.x), (xb + 0.01, c0.y + hz.y, c0.x + hz.x), (xa - 0.01, c0.y + hz.y, c0.x + hz.x),
                    (xa - 0.01, c1.y - hz.y, c1.x - hz.x), (xb + 0.01, c1.y - hz.y, c1.x - hz.x), (xb + 0.01, c1.y + hz.y, c1.x + hz.x), (xa - 0.01, c1.y + hz.y, c1.x + hz.x)], "chasis")
            d += paso
        d -= l
    # bastidor triangular naranja (por fuera) y ruedas
    xf = xb + 0.02 if s > 0 else xa - 0.02
    xo = xf + s * 0.06
    pts = [(z - 0.7, 0.42), (z + 0.7, 0.42), (z, 1.0)]
    for i in range(3):
        (za, ya), (zb, yb) = pts[i], pts[(i + 1) % 3]
        g.tubo((xo, ya, za), (xo, yb, zb), 0.1, k, lados=6)
    g.tubo((xo, 0.42, z), (xo, 1.0, z), 0.08, k, lados=6)
    g.push(0, 0, 0, 1)
    g.placa([(z - 0.45, 0.5), (z + 0.45, 0.5), (z, 0.86)], -xo - 0.02, -xo + 0.02, k)
    g.pop()
    for (zz, yy, rr) in ((z - 0.68, 0.42, 0.24), (z + 0.68, 0.42, 0.24), (z, 1.0, 0.2), (z - 0.25, 0.32, 0.15), (z + 0.25, 0.32, 0.15)):
        g.tubo((xf, yy, zz), (xf + s * 0.05, yy, zz), rr, "gris_tec", lados=10)
        g.tubo((xf + s * 0.05, yy, zz), (xf + s * 0.09, yy, zz), rr * 0.4, "chasis", lados=6)
    # buje y nieve pegada a la banda
    g.tubo((xo, 0.75, z), (xo + s * 0.12, 0.75, z), 0.2, "gris_tec", lados=8)
    g.tubo((xa + 0.05, 0.18, z - 0.5), (xb - 0.05, 0.18, z + 0.5), 0.16, "nieve", lados=6)


def oruga(g, x, z, giro, k="naranja"):
    """Explorador de cuatro orugas (lamina del usuario): cuatro orugas triangulares en brazos, casco
    largo naranja arriba y blanco abajo con franja negra, cabina de BURBUJA de cristal delante con
    cuadernas y la luz de dentro (asientos y consola), faros dobles bajos, ventana encendida y puerta
    con escalerilla en el costado, depositos con cinchas, baca con cajas atadas, parabolica, antenas,
    foco y dos escapes atras con vaho."""
    g.push(x, 0, z, giro)
    # --- orugas y brazos
    for sx in (-1, 1):
        for zz in (-1.85, 1.95):
            pod_oruga(g, sx * 1.45, zz, sx, k)
            g.tubo((sx * 1.1, 1.55, zz), (sx * 1.45, 0.78, zz), 0.16, "gris_tec", lados=8)
            g.caja(sx * 1.0 - 0.25, sx * 1.0 + 0.25, 1.35, 1.75, zz - 0.35, zz + 0.35, "gris_tec")
    # --- casco: seccion facetada extruida en z (blanco abajo, franja, naranja arriba)
    sec_b = [(-1.18, 1.25), (1.18, 1.25), (1.25, 1.42), (1.25, 1.9), (-1.25, 1.9), (-1.25, 1.42)]
    sec_n = [(-1.25, 1.98), (1.25, 1.98), (1.25, 2.62), (1.0, 2.95), (-1.0, 2.95), (-1.25, 2.62)]
    z0c, z1c = -1.15, 3.05
    sec_b = _contorno_redondo(sec_b, 0.12, 2)
    sec_n = _contorno_redondo(sec_n, 0.22, 3)
    g.placa(sec_b, z0c, z1c - 0.1, "casco")
    g.placa([(xx * 1.01, yy) for (xx, yy) in [(-1.25, 1.88), (1.25, 1.88), (1.25, 2.0), (-1.25, 2.0)]], z0c, z1c, "franja")
    g.placa(sec_n, z0c, z1c, k)
    # trasera achaflanada
    g.placa([(-1.1, 1.3), (1.1, 1.3), (1.1, 2.6), (0.9, 2.82), (-0.9, 2.82), (-1.1, 2.6)], z1c, z1c + 0.2, "casco_gris")
    # bajos oscuros
    g.caja(-1.0, 1.0, 1.05, 1.25, -1.0, 2.9, "chasis")
    # --- la burbuja de cristal: anillos de un elipsoide (mitad de arriba) de la nariz al casco
    nz = 7
    nu = 9
    zn, zb = -3.25, -1.05
    def anillo_b(t):
        sc = math.sqrt(max(0.0, 1.0 - (1.0 - t) ** 2))
        zz = zn + (zb - zn) * t
        return zz, [(math.cos(math.pi * u / (nu - 1)) * 1.18 * max(sc, 0.04), 1.42 + math.sin(math.pi * u / (nu - 1)) * 1.45 * max(sc, 0.04)) for u in range(nu)]
    ts = [0.12 + 0.88 * (i / (nz - 1)) ** 0.8 for i in range(nz)]
    an = [anillo_b(t) for t in ts]
    centro = Vector((0.0, 1.42, -1.05))
    for i in range(nz - 1):
        (za, pa), (zb2, pb2) = an[i], an[i + 1]
        for j in range(nu - 1):
            q = [Vector((pa[j][0], pa[j][1], za)), Vector((pa[j + 1][0], pa[j + 1][1], za)),
                 Vector((pb2[j + 1][0], pb2[j + 1][1], zb2)), Vector((pb2[j][0], pb2[j][1], zb2))]
            dd = [(v - centro).normalized() * 0.03 for v in q]
            g.hexa([tuple(q[0]), tuple(q[1]), tuple(q[2]), tuple(q[3]),
                    tuple(q[0] - dd[0]), tuple(q[1] - dd[1]), tuple(q[2] - dd[2]), tuple(q[3] - dd[3])], "cristal_burbuja")
    # cuadernas (anillos) y largueros oscuros
    for i in (2, 4, nz - 1):
        zz, pts = an[i]
        for j in range(nu - 1):
            g.tubo((pts[j][0], pts[j][1], zz), (pts[j + 1][0], pts[j + 1][1], zz), 0.045, "franja", lados=4)
    for j in (2, 4, 6):
        for i in range(nz - 1):
            g.tubo((an[i][1][j][0], an[i][1][j][1], an[i][0]), (an[i + 1][1][j][0], an[i + 1][1][j][1], an[i + 1][0]), 0.04, "franja", lados=4)
    # la nariz: aro oscuro con la rejilla del ventilador (lamina)
    zt, pt0 = an[0]
    g.tubo((0.0, 1.62, zt - 0.06), (0.0, 1.62, zt + 0.05), 0.36, "franja", lados=12)
    g.tubo((0.0, 1.62, zt - 0.08), (0.0, 1.62, zt - 0.06), 0.27, "gris_tec", lados=12)
    for j in range(5):
        a2 = 2 * math.pi * j / 5
        g.tubo((0.0, 1.62, zt - 0.09), (math.cos(a2) * 0.25, 1.62 + math.sin(a2) * 0.25, zt - 0.09), 0.035, "chasis", lados=4)
    # suelo de la cabina, consola y asientos (se ven por el cristal)
    g.caja(-1.15, 1.15, 1.25, 1.42, -3.0, -1.05, "casco")
    g.caja(-1.1, 1.1, 1.42, 1.46, -2.6, -1.1, "franja")
    g.hexa([(-0.9, 1.46, -2.75), (0.9, 1.46, -2.75), (0.9, 1.46, -2.45), (-0.9, 1.46, -2.45),
            (-0.9, 1.9, -2.6), (0.9, 1.9, -2.6), (0.9, 1.9, -2.35), (-0.9, 1.9, -2.35)], "franja")
    g.caja(-0.8, 0.8, 1.86, 1.9, -2.58, -2.4, "pantalla")
    for xs in (-0.5, 0.5):
        g.caja(xs - 0.28, xs + 0.28, 1.46, 1.85, -1.95, -1.45, k)
        g.caja(xs - 0.28, xs + 0.28, 1.85, 2.55, -1.5, -1.38, k)
        g.caja(xs - 0.2, xs + 0.2, 2.35, 2.6, -1.42, -1.36, "franja")
    g.ancla("luz", 0.0, 2.3, -2.0, 1.0, 0.65, 0.35, 5.0)
    g.caja(-0.35, 0.35, 2.7, 2.75, -2.1, -1.4, "luz_ambar")
    # morro blanco bajo la burbuja y faros dobles
    g.hexa([(-1.15, 1.0, -3.1), (1.15, 1.0, -3.1), (1.15, 1.0, -1.05), (-1.15, 1.0, -1.05),
            (-1.15, 1.42, -3.25), (1.15, 1.42, -3.25), (1.15, 1.42, -1.05), (-1.15, 1.42, -1.05)], "casco")
    g.caja(-1.05, 1.05, 0.85, 1.05, -3.25, -2.6, "franja")
    for xs in (-0.75, -0.45, 0.45, 0.75):
        g.caja(xs - 0.12, xs + 0.12, 0.88, 1.03, -3.28, -3.25, "luz_ambar")
    for xs in (-0.6, 0.6):
        g.caja(xs - 0.1, xs + 0.1, 1.2, 1.32, -3.2, -3.15, "luz_ambar")
    # --- costado: ventana encendida, puerta, escalerilla y depositos con cinchas
    for sx in (-1, 1):
        xw = sx * 1.25
        g.push(xw, 0, 0.0, 1 if sx > 0 else 3)
        # en este marco la cara es z = 0 mirando hacia fuera; x recorre el vehiculo (hacia atras en sx>0)
        g.placa(rect_redondo(0.0, 2.35, 0.75, 0.6, 0.12), 0.02, -0.05, "franja")
        g.placa(rect_redondo(0.0, 2.35, 0.6, 0.46, 0.08), -0.05, -0.062, "ventana")
        g.placa(rect_redondo(0.0, 1.95, 1.1, 1.75, 0.12), 0.0, -0.02, "casco_gris")
        g.pop()
        # escalerilla
        for kk in range(4):
            yy = 0.55 + kk * 0.25
            g.caja(xw + sx * 0.15 - 0.03, xw + sx * 0.15 + 0.03, yy, yy + 0.04, -0.3, 0.3, "gris_tec")
        for zz in (-0.3, 0.3):
            g.caja(xw + sx * 0.15 - 0.03, xw + sx * 0.15 + 0.03, 0.5, 1.3, zz - 0.03, zz + 0.03, "gris_tec")
        # depositos atras, en el costado
        for (yy, rr) in ((2.2, 0.22), (2.62, 0.18)):
            g.tubo((xw + sx * 0.25, yy, 0.9), (xw + sx * 0.25, yy, 2.7), rr, "franja", lados=8)
            for zz in (1.3, 2.3):
                g.tubo((xw + sx * 0.25, yy, zz - 0.05), (xw + sx * 0.25, yy, zz + 0.05), rr + 0.03, k, lados=8)
    # --- baca con cajas atadas, parabolica, antenas y el foco
    for sx in (-1, 1):
        g.tubo((sx * 0.95, 3.15, -0.6), (sx * 0.95, 3.15, 2.9), 0.04, "gris_tec", lados=5)
        for zz in (-0.6, 0.6, 1.8, 2.9):
            g.tubo((sx * 0.95, 2.95, zz), (sx * 0.95, 3.15, zz), 0.03, "gris_tec", lados=4)
    for (cx, cz, w, d, h, kk) in ((-0.45, 1.55, 0.8, 1.1, 0.55, "verde_mil"), (0.45, 1.55, 0.8, 1.1, 0.55, "casco_gris"),
                                 (-0.4, 2.55, 0.7, 0.8, 0.45, "casco_gris"), (0.4, 2.55, 0.75, 0.8, 0.5, "verde_mil"), (0.0, 1.6, 0.7, 0.9, 0.4, "verde_mil")):
        y0 = 2.95 if kk != "verde_mil" or cx != 0.0 else 3.5
        g.caja(cx - w / 2, cx + w / 2, y0, y0 + h, cz - d / 2, cz + d / 2, kk)
        g.caja(cx - w / 2 - 0.01, cx + w / 2 + 0.01, y0 + h * 0.45, y0 + h * 0.55, cz - d / 2 - 0.01, cz + d / 2 + 0.01, "franja")
        g.caja(cx - 0.04, cx + 0.04, y0 - 0.01, y0 + h + 0.01, cz - d / 2 - 0.015, cz + d / 2 + 0.015, k)
        g.caja(cx - w / 2 + 0.05, cx + w / 2 - 0.05, y0 + h, y0 + h + 0.06, cz - d / 2 + 0.05, cz + d / 2 - 0.05, "nieve")
    g.cil(-0.5, 2.95, 0.0, 0.08, 0.06, 0.7, "gris_tec", lados=6)
    plato(g, (-0.5, 3.75, -0.05), (-0.2, 0.55, -0.8), 0.5, 0.14, "casco", lados=14, anillos=3)
    g.cil(0.3, 2.95, -0.2, 0.05, 0.04, 1.1, "gris_tec", lados=5)
    for yy in (3.75, 4.0):
        g.tubo((0.0, yy, -0.2), (0.6, yy, -0.2), 0.12, "casco_gris", lados=6)
    g.caja(-0.95, -0.65, 2.95, 3.35, -0.95, -0.75, "chasis")
    g.caja(-0.92, -0.68, 3.0, 3.3, -0.96, -0.95, "luz_ambar")
    # --- hidraulicos naranjas de los brazos y barandilla del techo
    for sx in (-1, 1):
        for zz in (-1.85, 1.95):
            g.tubo((sx * 1.15, 2.1, zz + 0.35 * (1 if zz < 0 else -1)), (sx * 1.42, 1.05, zz), 0.07, k, lados=6)
            g.tubo((sx * 1.15, 2.1, zz + 0.35 * (1 if zz < 0 else -1)), (sx * 1.3, 1.6, zz + 0.15 * (1 if zz < 0 else -1)), 0.1, "gris_tec", lados=6)
        g.caja(sx * 1.26 - 0.02, sx * 1.26 + 0.02, 1.3, 1.85, -0.75, -0.72, "franja")
        g.caja(sx * 1.26 - 0.02, sx * 1.26 + 0.02, 1.3, 1.85, 0.72, 0.75, "franja")
        g.caja(sx * 1.27 - 0.03, sx * 1.27 + 0.03, 2.02, 2.06, -1.05, 3.0, "luz_ambar")
    # --- escapes atras con vaho
    for sx in (-0.5, 0.5):
        g.tubo((sx, 2.1, z1c + 0.2), (sx, 2.1, z1c + 0.65), 0.14, "chasis", lados=8)
        g.tubo((sx, 2.1, z1c + 0.65), (sx, 2.1, z1c + 0.7), 0.17, "gris_tec", lados=8)
    g.ancla("humo", 0.5, 2.15, z1c + 0.8)
    for sx in (-1, 1):
        g.caja(sx * 0.9 - 0.12, sx * 0.9 + 0.12, 1.5, 1.7, z1c + 0.2, z1c + 0.24, "luz_roja")
    g.pop()
    hx, hz = rq(1.75, 3.3, giro)
    g.solido(x - abs(hx), x + abs(hx), 0.0, 3.3, z - abs(hz), z + abs(hz))


def moto_nieve(g, x, z, giro, k="naranja"):
    """Moto de nieve de la lamina: casco FACETADO (naranja arriba delante, blanco en los costados,
    oscuro abajo), faro rectangular grande, salpicadero con pilotos verdes, manillar, asiento oscuro,
    cola con tiras de luz ambar; suspension delantera de brazos con amortiguador naranja y esquis con
    la punta curvada y el asa naranja; oruga detras con su brazo naranja."""
    g.push(x, 0, z, giro)
    def color(n, c):
        if n.y < -0.4:
            return "franja"
        if c.y < 0.55:
            return "franja"
        if n.y > 0.45 and c.z < 0.2:
            return k
        if abs(n.x) > 0.55 and c.y > 0.62 and c.z < 0.0 and c.z > -0.9:
            return k
        return "casco"
    anillos = [
        (-1.36, [(-0.2, 0.46), (0.2, 0.46), (0.26, 0.6), (0.2, 0.78), (0.0, 0.82), (-0.2, 0.78), (-0.26, 0.6)]),
        (-1.05, [(-0.34, 0.36), (0.34, 0.36), (0.44, 0.56), (0.36, 0.84), (0.0, 0.94), (-0.36, 0.84), (-0.44, 0.56)]),
        (-0.55, [(-0.42, 0.32), (0.42, 0.32), (0.5, 0.6), (0.4, 0.92), (0.0, 1.04), (-0.4, 0.92), (-0.5, 0.6)]),
        (-0.1, [(-0.42, 0.32), (0.42, 0.32), (0.48, 0.58), (0.4, 0.78), (0.0, 0.84), (-0.4, 0.78), (-0.48, 0.58)]),
        (0.6, [(-0.4, 0.36), (0.4, 0.36), (0.44, 0.56), (0.38, 0.7), (0.0, 0.74), (-0.38, 0.7), (-0.44, 0.56)]),
        (1.38, [(-0.34, 0.42), (0.34, 0.42), (0.38, 0.56), (0.32, 0.66), (0.0, 0.68), (-0.32, 0.66), (-0.38, 0.56)]),
    ]
    _loft(g, anillos, color)
    # faro rectangular grande en el morro
    g.caja(-0.21, 0.21, 0.5, 0.74, -1.37, -1.3, "franja")
    g.caja(-0.18, 0.18, 0.53, 0.71, -1.39, -1.37, "luz_ambar")
    # pilotos verde/ambar a los lados del morro y el salpicadero
    for sx in (-1, 1):
        g.caja(sx * 0.33 - 0.05, sx * 0.33 + 0.05, 0.48, 0.52, -1.07, -1.03, "luz_verde")
    g.hexa([(-0.2, 0.98, -0.62), (0.2, 0.98, -0.62), (0.2, 0.98, -0.42), (-0.2, 0.98, -0.42),
            (-0.18, 1.1, -0.55), (0.18, 1.1, -0.55), (0.18, 1.1, -0.42), (-0.18, 1.1, -0.42)], "franja")
    for xs in (-0.1, 0.0, 0.1):
        g.caja(xs - 0.03, xs + 0.03, 1.08, 1.11, -0.52, -0.48, "luz_verde" if xs < 0.05 else "luz_roja")
    # defensa tubular delante del morro, estribos y paramanos
    g.tubo((-0.3, 0.3, -1.42), (-0.24, 0.62, -1.5), 0.03, "gris_tec", lados=5)
    g.tubo((0.3, 0.3, -1.42), (0.24, 0.62, -1.5), 0.03, "gris_tec", lados=5)
    g.tubo((-0.24, 0.62, -1.5), (0.24, 0.62, -1.5), 0.03, "gris_tec", lados=5)
    g.tubo((-0.3, 0.3, -1.42), (-0.3, 0.3, -1.1), 0.03, "gris_tec", lados=5)
    g.tubo((0.3, 0.3, -1.42), (0.3, 0.3, -1.1), 0.03, "gris_tec", lados=5)
    for sx in (-1, 1):
        g.caja(sx * 0.5 - 0.1, sx * 0.5 + 0.1, 0.36, 0.4, -0.2, 0.75, "rejilla")
        g.hexa([(sx * 0.33, 1.16, -0.42), (sx * 0.48, 1.16, -0.42), (sx * 0.48, 1.16, -0.3), (sx * 0.33, 1.16, -0.3),
                (sx * 0.33, 1.3, -0.48), (sx * 0.5, 1.3, -0.48), (sx * 0.5, 1.3, -0.4), (sx * 0.33, 1.3, -0.4)], k)
    # manillar
    g.tubo((0.0, 1.0, -0.35), (0.0, 1.22, -0.3), 0.035, "chasis", lados=5)
    g.tubo((-0.38, 1.22, -0.3), (0.38, 1.22, -0.3), 0.025, "chasis", lados=5)
    for sx in (-1, 1):
        g.tubo((sx * 0.28, 1.22, -0.3), (sx * 0.4, 1.22, -0.3), 0.04, "franja", lados=6)
        g.caja(sx * 0.3 - 0.05, sx * 0.3 + 0.05, 1.18, 1.26, -0.4, -0.32, "franja")
    # asiento largo y oscuro, con el respaldo de pasajero
    g.caja(-0.24, 0.24, 0.78, 0.94, -0.15, 0.95, "franja")
    g.caja(-0.22, 0.22, 0.94, 0.98, -0.1, 0.9, "chasis")
    g.caja(-0.22, 0.22, 0.94, 1.15, 0.92, 1.02, "franja")
    # cola: tiras de luz ambar a los lados y piloto trasero
    for sx in (-1, 1):
        g.caja(sx * 0.37 - 0.02, sx * 0.37 + 0.02, 0.58, 0.62, 0.6, 1.25, "luz_ambar")
    g.caja(-0.15, 0.15, 0.52, 0.6, 1.36, 1.38, "luz_roja")
    # suspension delantera y esquis
    for sx in (-1, 1):
        xs = sx * 0.55
        g.tubo((sx * 0.35, 0.5, -0.95), (xs, 0.22, -0.82), 0.03, "gris_tec", lados=4)
        g.tubo((sx * 0.35, 0.42, -0.55), (xs, 0.22, -0.72), 0.03, "gris_tec", lados=4)
        g.tubo((sx * 0.38, 0.75, -0.72), (xs, 0.2, -0.76), 0.045, "chasis", lados=6)
        for kk in range(5):
            t = 0.25 + kk * 0.12
            q = Vector((sx * 0.38, 0.75, -0.72)).lerp(Vector((xs, 0.2, -0.76)), t)
            g.tubo((q.x, q.y + 0.025, q.z), (q.x, q.y - 0.025, q.z), 0.065, k, lados=8)
        g.caja(xs - 0.05, xs + 0.05, 0.12, 0.22, -0.85, -0.65, "chasis")
        # esqui: suela, punta curvada y asa naranja
        g.caja(xs - 0.09, xs + 0.09, 0.02, 0.07, -1.3, -0.15, "franja")
        g.caja(xs - 0.09, xs + 0.09, 0.0, 0.02, -1.25, -0.2, "casco")
        g.hexa([(xs - 0.09, 0.02, -1.3), (xs + 0.09, 0.02, -1.3), (xs + 0.09, 0.07, -1.3), (xs - 0.09, 0.07, -1.3),
                (xs - 0.09, 0.26, -1.55), (xs + 0.09, 0.26, -1.55), (xs + 0.09, 0.31, -1.55), (xs - 0.09, 0.31, -1.55)], "franja")
        g.tubo((xs, 0.07, -1.0), (xs, 0.35, -1.25), 0.03, k, lados=5)
        g.tubo((xs, 0.35, -1.25), (xs, 0.3, -1.5), 0.03, k, lados=5)
    # oruga trasera con su brazo naranja y ruedas
    _perfil_lateral(g, _obround(0.0, 1.25, 0.22, 0.2, 4), -0.26, 0.26, "franja")
    for j in range(11):
        zz = 0.0 + j * 1.25 / 10
        g.caja(-0.27, 0.27, -0.01, 0.03, zz - 0.04, zz + 0.04, "chasis")
    for sx in (-1, 1):
        g.tubo((sx * 0.29, 0.42, 0.15), (sx * 0.29, 0.16, 1.1), 0.035, k, lados=5)
        for zz in (0.25, 0.75, 1.2):
            g.tubo((sx * 0.27, 0.2, zz), (sx * 0.31, 0.2, zz), 0.1, "gris_tec", lados=8)
    g.pop()
    hx, hz = rq(0.65, 1.55, giro)
    g.solido(x - abs(hx), x + abs(hx), 0.0, 1.2, z - abs(hz), z + abs(hz))


def trineo_carga(nombre, carga):
    """Trineo de carga flotante (el que pasea la vida entre el muelle y el almacen): plataforma de casco
    con patines, faldon de luz azul debajo y la carga atada."""
    g = G(741 if carga else 742)
    g.caja(-0.9, 0.9, 0.35, 0.55, -1.5, 1.5, "casco")
    g.caja(-0.95, 0.95, 0.4, 0.48, -1.55, 1.55, "franja")
    for s in (-1, 1):
        g.caja(s * 0.75 - 0.06, s * 0.75 + 0.06, 0.08, 0.14, -1.4, 1.4, "chasis")
        g.tubo((s * 0.75, 0.14, -1.4), (s * 0.75, 0.42, -1.7), 0.05, "chasis", lados=4)
        for zz in (-0.9, 0.9):
            g.caja(s * 0.75 - 0.04, s * 0.75 + 0.04, 0.14, 0.35, zz - 0.04, zz + 0.04, "chasis")
    g.caja(-0.6, 0.6, 0.3, 0.35, -1.2, 1.2, "holo_azul")
    g.caja(-0.7, 0.7, 0.55, 1.1, -1.55, -1.35, "casco_gris")
    g.caja(-0.4, 0.4, 0.8, 1.0, -1.56, -1.55, "luz_ambar")
    if carga:
        caja_tec(g, 0.0, -0.5, 0.55, 1.1, 0.7, 0, "casco", "naranja")
        caja_tec(g, -0.2, 0.75, 0.55, 0.9, 0.6, 0, "naranja", "franja")
        caja_tec(g, 0.15, 0.7, 1.15, 0.7, 0.45, 0, "casco_gris", "naranja")
        for zz in (-0.5, 0.75):
            g.tubo((-0.75, 0.55, zz), (0.75, 0.55, zz), 0.015, "franja", lados=3)
    return g.objeto(nombre, (1.9, 3.4), 1.8, bisel=0.0)


def p_vehiculo(nombre, cual, semilla):
    g = G(semilla)
    if cual == "oruga":
        oruga(g, 0.0, 0.0, 0)
        dims = (3.6, 7.2)
    elif cual == "rover":
        rover(g, 0.0, 0.0, 0)
        dims = (2.6, 3.4)
    else:
        moto_nieve(g, -0.75, 0.0, 0)
        moto_nieve(g, 0.75, 0.35, 0)
        dims = (2.8, 3.4)
    return g.objeto(nombre, dims, 4.3, bisel=0.0)


# ============================================================ cantina y tienda (se visitan por dentro)
# Modulos grandes con la fachada en el COSTADO largo (-Z): muros rectos hasta Hw y la boveda del techo
# por encima. Huecos abiertos de verdad en la fachada; lo de dentro va en <pieza>_dentro (LocalPueblo.gd).
# Anclas para el cliente y para server/interiores.js: sala, abertura, puerta, vdentro, puestero, luz.

def muro_huecos(g, x0, x1, za, zb, y0, y1, huecos, k):
    """Muro recto (x0..x1, grueso za..zb) de y0 a y1 con huecos [(xa, xb, ya, yb)] abiertos."""
    cortes = [x0]
    hs = sorted(huecos)
    for (xa, xb, ya, yb) in hs:
        cortes += [xa, xb]
    cortes.append(x1)
    for j in range(len(cortes) - 1):
        xa, xb = cortes[j], cortes[j + 1]
        if xb - xa < 1e-4:
            continue
        if j % 2 == 0:
            g.caja(xa, xb, y0, y1, za, zb, k, solido=True)
        else:
            (_, _, ya, yb) = hs[j // 2]
            if ya > 1e-4:
                g.caja(xa, xb, y0, y0 + ya, za, zb, k, solido=True)
            g.caja(xa, xb, y0 + yb, y1, za, zb, k, solido=True)


def cascara(g, L, W, Hw, sube, e, huecos, semilla, techo_int=0.25, bandas=None, k="casco"):
    """El casco hueco de un local: fachada (-Z) con huecos, fondo, testas con la boveda, boveda de
    techo con grueso, falso techo de la sala, zocalo oscuro, franjas, nieve y carambanos. Deja las
    anclas sala y abertura. Devuelve (X0, X1, Z0, Z1, H) de la sala."""
    z0, z1 = -W / 2, W / 2
    x0, x1 = -L / 2, L / 2
    muro_huecos(g, x0, x1, z0, z0 + e, 0.0, Hw, huecos, k)
    g.caja(x0, x1, 0.0, Hw, z1 - e, z1, k, solido=True)
    # boveda: arco de z0 a z1 por encima de Hw
    n = 10
    arco = [(z0 + (z1 - z0) * (0.5 - 0.5 * math.cos(math.pi * i / n)), Hw + sube * math.sin(math.pi * i / n)) for i in range(n + 1)]
    arco_i = [(z0 + e + (z1 - z0 - 2 * e) * (0.5 - 0.5 * math.cos(math.pi * i / n)), Hw + (sube - e) * math.sin(math.pi * i / n)) for i in range(n + 1)]
    for i in range(n):
        (za_, ya_), (zb_, yb_) = arco[i], arco[i + 1]
        (zc_, yc_), (zd_, yd_) = arco_i[i], arco_i[i + 1]
        g.hexa([(x0, yc_, zc_), (x1, yc_, zc_), (x1, yd_, zd_), (x0, yd_, zd_),
                (x0, ya_, za_), (x1, ya_, za_), (x1, yb_, zb_), (x0, yb_, zb_)], k)
    # testas (perfil: rectangulo + arco), con el grueso hacia dentro
    perfil = [(z0, 0.0), (z1, 0.0)] + [(zz, yy) for (zz, yy) in arco[::-1]]
    g.push(0, 0, 0, 1)
    # en el marco girado: x del marco = z del local; z del marco = -x
    g.placa(perfil, -x1, -x1 + e, k)
    g.placa(perfil, -x0 - e, -x0, k)
    g.pop()
    g.solido(x0, x0 + e, 0.0, Hw + sube, z0, z1)
    g.solido(x1 - e, x1, 0.0, Hw + sube, z0, z1)
    g.solido(x0, x1, Hw - techo_int, Hw + sube, z0, z1)
    # falso techo de la sala
    g.caja(x0 + e, x1 - e, Hw - techo_int, Hw, z0 + e, z1 - e, "madera_clara")
    # zocalo oscuro alrededor
    g.caja(x0 - 0.05, x1 + 0.05, 0.0, 0.35, z0 - 0.05, z0 + 0.1, "franja")
    g.caja(x0 - 0.05, x1 + 0.05, 0.0, 0.35, z1 - 0.1, z1 + 0.05, "franja")
    # franjas: arco por fuera y bajada por la fachada y el fondo (donde no hay hueco)
    bandas = bandas if bandas is not None else [x0 + 0.25, x1 - 0.25]
    for xb in bandas:
        w = 0.42 if abs(abs(xb) - (L / 2 - 0.25)) < 0.01 else 0.3
        for i in range(n):
            (za_, ya_), (zb_, yb_) = arco[i], arco[i + 1]
            na = Vector((0.0, ya_ - Hw, za_)).normalized() if i else Vector((0, 0, -1))
            nb = Vector((0.0, yb_ - Hw, zb_)).normalized() if i + 1 < n else Vector((0, 0, 1))
            g.hexa([(xb - w / 2, ya_, za_), (xb + w / 2, ya_, za_), (xb + w / 2, yb_, zb_), (xb - w / 2, yb_, zb_),
                    (xb - w / 2, ya_ + na.y * 0.08, za_ + na.z * 0.08), (xb + w / 2, ya_ + na.y * 0.08, za_ + na.z * 0.08),
                    (xb + w / 2, yb_ + nb.y * 0.08, zb_ + nb.z * 0.08), (xb - w / 2, yb_ + nb.y * 0.08, zb_ + nb.z * 0.08)], "franja")
        tapa = any(xa - 0.3 < xb < xb2 + 0.3 for (xa, xb2, _, _) in huecos)
        if not tapa:
            g.caja(xb - w / 2, xb + w / 2, 0.0, Hw, z0 - 0.08, z0, "franja")
        g.caja(xb - w / 2, xb + w / 2, 0.0, Hw, z1, z1 + 0.08, "franja")
    # costuras de paneles en la fachada y el fondo
    for (zz, s_) in ((z0, -1), (z1, 1)):
        for yy in (1.05, Hw - 0.35):
            g.caja(x0 + 0.3, x1 - 0.3, yy, yy + 0.05, zz + s_ * 0.0 - 0.02, zz + s_ * 0.0 + 0.02, "casco_gris")
    # testas: marco oscuro grueso siguiendo el perfil (como los modulos)
    for xb in (x0, x1):
        s_ = -1 if xb == x0 else 1
        for i in range(n):
            (za_, ya_), (zb_, yb_) = arco[i], arco[i + 1]
            g.hexa([(xb - 0.05 * s_, ya_ - 0.3, za_ * 0.92), (xb + 0.05 * s_, ya_ - 0.3, za_ * 0.92), (xb + 0.05 * s_, yb_ - 0.3, zb_ * 0.92), (xb - 0.05 * s_, yb_ - 0.3, zb_ * 0.92),
                    (xb - 0.05 * s_, ya_ + 0.06, za_ * 1.01), (xb + 0.05 * s_, ya_ + 0.06, za_ * 1.01), (xb + 0.05 * s_, yb_ + 0.06, zb_ * 1.01), (xb - 0.05 * s_, yb_ + 0.06, zb_ * 1.01)], "franja")
        for zz in (z0, z1):
            g.caja(xb - 0.05, xb + 0.05, 0.0, Hw, zz - 0.06 if zz == z0 else zz - 0.3, zz + 0.3 if zz == z0 else zz + 0.06, "franja")
    # nieve sobre la boveda y carambanos en los aleros
    for i in range(n):
        (za_, ya_), (zb_, yb_) = arco[i], arco[i + 1]
        ta, tb = math.pi * i / n, math.pi * (i + 1) / n
        if math.sin(ta) < 0.45 and math.sin(tb) < 0.45:
            continue
        ga, gb = 0.06 + 0.28 * math.sin(ta) ** 2, 0.06 + 0.28 * math.sin(tb) ** 2
        na = Vector((0.0, (ya_ - Hw) / max(sube, 0.1), (za_) / (W / 2))).normalized()
        nb = Vector((0.0, (yb_ - Hw) / max(sube, 0.1), (zb_) / (W / 2))).normalized()
        g.hexa([(x0 + 0.1, ya_, za_), (x1 - 0.1, ya_, za_), (x1 - 0.1, yb_, zb_), (x0 + 0.1, yb_, zb_),
                (x0 + 0.1, ya_ + na.y * ga, za_ + na.z * ga), (x1 - 0.1, ya_ + na.y * ga, za_ + na.z * ga),
                (x1 - 0.1, yb_ + nb.y * gb, zb_ + nb.z * gb), (x0 + 0.1, yb_ + nb.y * gb, zb_ + nb.z * gb)], "nieve")
    carambanos(g, x0 + 0.3, x1 - 0.3, Hw + 0.15, z0 - 0.04, int(L * 1.6), semilla, 0.45)
    carambanos(g, x0 + 0.3, x1 - 0.3, Hw + 0.15, z1 + 0.04, int(L * 1.2), semilla + 1, 0.4)
    # para server/interiores.js y LocalPueblo.gd
    X0, X1, Z0, Z1, H = x0 + e, x1 - e, z0 + e, z1 - e, Hw - techo_int
    g.ancla("sala", X0, 0.0, Z0)
    g.ancla("sala", X1, H, Z1)
    for (xa, xb, ya, yb) in huecos:
        g.ancla("abertura", xa, ya, Z0, xb, yb)
    return X0, X1, Z0, Z1, H


def ventana_local(g, x, y0, y1, zw, w, e):
    """Ventana encendida de la fachada de un local (con su ancla vdentro para el interior)."""
    cy, h = (y0 + y1) / 2, y1 - y0
    g.placa(rect_redondo(x, cy, w + 0.2, h + 0.2, 0.18), zw + 0.02, zw - 0.06, "franja")
    g.placa(rect_redondo(x, cy, w, h, 0.12), zw - 0.06, zw - 0.075, "ventana")
    g.caja(x - 0.03, x + 0.03, y0, y1, zw - 0.09, zw - 0.07, "franja")
    g.caja(x - w / 2 - 0.15, x + w / 2 + 0.15, y0 - 0.2, y0 - 0.1, zw - 0.25, zw, "casco_gris")
    g.caja(x - w / 2 - 0.1, x + w / 2 + 0.1, y0 - 0.1, y0 - 0.03, zw - 0.22, zw - 0.02, "nieve")
    g.ancla("vdentro", x, y0, zw + e, w, y1)
    g.ancla("luz", x, cy, zw - 0.9, 1.0, 0.6, 0.3, 6.0)


CANT = dict(L=14.0, W=9.0, Hw=3.6, sube=1.9, e=0.35)
TIEN = dict(L=9.0, W=7.0, Hw=3.3, sube=1.5, e=0.35)


def cantina():
    """«La cantina» de la base: modulo grande con la puerta doble abierta en la fachada, porche con
    marquesina y cartel de neon (una jarra), dos ventanas encendidas, bidones, banco, estufa de
    exterior y respiraderos con vaho."""
    g = G(801)
    a = g.azar
    c = CANT
    L, W, Hw, e = c["L"], c["W"], c["Hw"], c["e"]
    huecos = [(-1.2, 1.2, 0.0, 2.6)]
    cascara(g, L, W, Hw, c["sube"], e, huecos, 801, bandas=[-L / 2 + 0.25, -6.2 + 2.9, -2.4, 2.4, 6.2 - 2.9, L / 2 - 0.25])
    zw = -W / 2
    # puerta: marco encendido, hojas corridas dentro del muro, umbral de rejilla
    g.caja(-1.45, 1.45, 2.6, 2.9, zw - 0.1, zw + 0.02, "franja")
    for s in (-1, 1):
        g.caja(min(s * 1.2, s * 1.45), max(s * 1.2, s * 1.45), 0.0, 2.9, zw - 0.1, zw + 0.02, "franja")
        g.caja(s * 1.25 - 0.03, s * 1.25 + 0.03, 0.1, 2.75, zw - 0.12, zw - 0.1, "anillo")
    g.caja(-1.2, 1.2, 2.65, 2.71, zw - 0.12, zw - 0.1, "anillo")
    g.caja(-1.3, 1.3, 0.0, 0.08, zw - 0.6, zw + e, "rejilla")
    g.ancla("puerta", 0.0, 0.0, zw - 0.6, 0)
    # porche: marquesina sobre dos postes, con nieve y carambanos
    for s in (-1, 1):
        g.caja(s * 2.6 - 0.09, s * 2.6 + 0.09, 0.0, 3.2, zw - 2.4, zw - 2.22, "chasis")
    g.hexa([(-3.0, 3.25, zw - 2.5), (3.0, 3.25, zw - 2.5), (3.0, 3.45, zw), (-3.0, 3.45, zw),
            (-3.0, 3.38, zw - 2.5), (3.0, 3.38, zw - 2.5), (3.0, 3.58, zw), (-3.0, 3.58, zw)], "casco_gris")
    g.hexa([(-2.95, 3.38, zw - 2.45), (2.95, 3.38, zw - 2.45), (2.95, 3.58, zw - 0.05), (-2.95, 3.58, zw - 0.05),
            (-2.85, 3.55, zw - 2.35), (2.85, 3.55, zw - 2.35), (2.85, 3.78, zw - 0.1), (-2.85, 3.78, zw - 0.1)], "nieve")
    g.caja(-2.9, 2.9, 3.2, 3.26, zw - 2.48, zw - 2.42, "luz_ambar")
    carambanos(g, -2.9, 2.9, 3.22, zw - 2.5, 14, 802, 0.5)
    g.ancla("luz", 0.0, 3.0, zw - 1.4, 1.0, 0.6, 0.3, 9.0)
    # cartel de neon con una jarra, en la boveda sobre el porche
    g.push(0.0, 0.0, zw - 0.05, 0)
    g.caja(-2.0, 2.0, 3.85, 5.0, -0.15, 0.3, "franja")
    for (x0, x1, y0, y1) in ((-1.9, 1.9, 4.88, 4.94), (-1.9, 1.9, 3.92, 3.98), (-1.9, -1.84, 3.92, 4.94), (1.84, 1.9, 3.92, 4.94)):
        g.caja(x0, x1, y0, y1, -0.19, -0.15, "anillo")
    g.caja(-0.35, 0.25, 4.1, 4.75, -0.19, -0.16, "luz_ambar")
    g.caja(-0.3, 0.2, 4.6, 4.78, -0.2, -0.19, "casco")
    for (y0, y1) in ((4.2, 4.28), (4.55, 4.63)):
        g.caja(0.25, 0.48, y0, y1, -0.19, -0.16, "luz_ambar")
    g.caja(0.42, 0.5, 4.2, 4.63, -0.19, -0.16, "luz_ambar")
    for x in (-1.5, -1.1, 1.1, 1.5):
        g.caja(x - 0.1, x + 0.1, 4.2, 4.6, -0.19, -0.16, "holo_azul" if x > 0 else "anillo")
    g.caja(-2.05, 2.05, 5.0, 5.15, -0.2, 0.3, "nieve")
    g.pop()
    # ventanas
    for x in (-4.6, 4.6):
        ventana_local(g, x, 1.1, 2.4, zw, 1.6, e)
    # bidones, banco y estufa de exterior
    for (x, z) in ((-5.9, zw - 0.6), (-6.4, zw - 1.2), (6.1, zw - 0.7)):
        g.cil(x, 0.0, z, 0.3, 0.3, 0.9, a.choice(("naranja", "casco_azul")), lados=10)
        g.cil(x, 0.9, z, 0.28, 0.22, 0.08, "nieve", lados=8)
    g.caja(2.9, 4.4, 0.42, 0.5, zw - 0.6, zw - 0.2, "madera")
    for x in (3.0, 4.3):
        g.caja(x - 0.05, x + 0.05, 0.0, 0.42, zw - 0.55, zw - 0.25, "chasis")
    g.solido(2.9, 4.4, 0.0, 0.5, zw - 0.6, zw - 0.2)
    g.cil(-3.6, 0.0, zw - 1.2, 0.25, 0.2, 1.6, "chasis", lados=8, solido=True)
    g.cil(-3.6, 1.6, zw - 1.2, 0.45, 0.45, 0.35, "franja", lados=8)
    g.cil(-3.6, 1.62, zw - 1.2, 0.4, 0.4, 0.3, "luz_ambar", lados=8)
    g.cil(-3.6, 1.95, zw - 1.2, 0.55, 0.1, 0.25, "chasis", lados=8)
    # respiraderos en la boveda
    for x in (-5.0, 4.0):
        g.cil(x, Hw + c["sube"] - 0.2, 1.4, 0.32, 0.3, 0.6, "gris_tec", lados=10)
        g.cil(x, Hw + c["sube"] + 0.4, 1.4, 0.4, 0.4, 0.08, "franja", lados=10)
        g.ancla("humo", x, Hw + c["sube"] + 0.6, 1.4)
    ventisquero(g, -L / 2 - 0.3, 0.5, 5.0, 1.2, 0.8, math.pi / 2, 803)
    ventisquero(g, 2.0, W / 2 + 0.3, 6.0, 1.4, 0.7, 0.0, 804)
    g.ancla("cable", 0.0, Hw + 0.5, zw - 0.1)
    return g.objeto("pn_cantina", (L, W), Hw + c["sube"] + 0.6, bisel=0.1)


def tienda():
    """Tienda de repuestos del chatarrero: modulo con el mostrador abierto a la calle bajo una visera
    con nieve, la puerta lateral, genero sobre el mostrador, piezas colgadas, cofres y un cartel
    holografico azul."""
    g = G(811)
    c = TIEN
    L, W, Hw, e = c["L"], c["W"], c["Hw"], c["e"]
    huecos = [(-2.8, 1.2, 1.05, 2.5), (2.1, 3.1, 0.0, 2.2)]
    cascara(g, L, W, Hw, c["sube"], e, huecos, 811, bandas=[-L / 2 + 0.25, -1.4, 1.6, L / 2 - 0.25])
    zw = -W / 2
    # mostrador
    g.caja(-2.9, 1.3, 0.9, 1.05, zw - 0.45, zw + 0.8, "casco_gris")
    g.caja(-2.8, 1.2, 0.0, 0.9, zw - 0.25, zw + 0.7, "franja")
    g.caja(-2.8, 1.2, 0.5, 0.56, zw - 0.27, zw - 0.25, "luz_ambar")
    g.solido(-2.9, 1.3, 0.0, 1.05, zw - 0.45, zw + 0.8)
    g.caja(-3.0, 1.4, 2.5, 2.7, zw - 0.12, zw + 0.02, "franja")
    for (x0, x1) in ((-3.0, -2.8), (1.2, 1.4)):
        g.caja(x0, x1, 1.05, 2.5, zw - 0.1, zw + 0.02, "franja")
    # genero
    g.caja(-2.5, -1.9, 1.05, 1.4, zw - 0.35, zw - 0.05, "casco")
    g.caja(-2.45, -1.95, 1.4, 1.43, zw - 0.3, zw - 0.1, "holo_azul")
    g.cil(-1.3, 1.05, zw - 0.2, 0.14, 0.14, 0.4, "metal", lados=10)
    g.caja(-0.8, 0.0, 1.05, 1.25, zw - 0.4, zw - 0.1, "verde_mil")
    g.cil(0.6, 1.05, zw - 0.25, 0.16, 0.16, 0.2, "naranja", lados=10)
    for k, x in enumerate((-2.4, -1.6, -0.8, 0.0, 0.8)):
        g.tubo((x, 2.45, zw - 0.2), (x, 2.15, zw - 0.2), 0.01, "chasis", lados=4)
        if k % 2:
            g.cil(x, 1.85, zw - 0.2, 0.1, 0.12, 0.3, "metal", lados=8)
        else:
            g.caja(x - 0.12, x + 0.12, 1.85, 2.15, zw - 0.25, zw - 0.15, "gris_tec")
    # visera sobre el mostrador
    g.hexa([(-3.3, 2.75, zw - 1.9), (1.7, 2.75, zw - 1.9), (1.7, 3.0, zw), (-3.3, 3.0, zw),
            (-3.3, 2.88, zw - 1.9), (1.7, 2.88, zw - 1.9), (1.7, 3.13, zw), (-3.3, 3.13, zw)], "naranja")
    g.hexa([(-3.25, 2.88, zw - 1.85), (1.65, 2.88, zw - 1.85), (1.65, 3.13, zw - 0.05), (-3.25, 3.13, zw - 0.05),
            (-3.15, 3.05, zw - 1.75), (1.55, 3.05, zw - 1.75), (1.55, 3.32, zw - 0.1), (-3.15, 3.32, zw - 0.1)], "nieve")
    for x in (-3.1, 1.5):
        g.tubo((x, 2.78, zw - 1.85), (x, 2.0, zw), 0.04, "chasis", lados=4)
    carambanos(g, -3.2, 1.6, 2.77, zw - 1.92, 12, 812, 0.4)
    g.ancla("puestero", -0.8, 0.0, zw + 1.15)
    g.ancla("luz", -0.8, 2.3, zw - 1.2, 0.5, 0.8, 1.0, 6.0)
    # puerta lateral con marco encendido
    g.caja(1.95, 3.25, 2.2, 2.45, zw - 0.1, zw + 0.02, "franja")
    for x in (1.95, 3.1):
        g.caja(x, x + 0.15, 0.0, 2.45, zw - 0.1, zw + 0.02, "franja")
    g.caja(2.1, 3.1, 2.22, 2.27, zw - 0.12, zw - 0.1, "anillo")
    g.caja(2.0, 3.2, 0.0, 0.08, zw - 0.5, zw + e, "rejilla")
    g.ancla("puerta", 2.6, 0.0, zw - 0.6, 0)
    # cartel holo azul sobre la boveda
    g.push(2.6, Hw + c["sube"] - 0.3, 0.0, 0)
    g.cil(0.0, 0.0, 0.0, 0.05, 0.05, 1.0, "chasis", lados=5)
    for (x0, x1, y0, y1) in ((-0.55, 0.55, 1.6, 1.68), (-0.55, 0.55, 1.0, 1.08), (-0.55, -0.47, 1.08, 1.6), (0.47, 0.55, 1.08, 1.6)):
        g.caja(x0, x1, y0, y1, -0.04, 0.04, "holo_azul")
    g.caja(-0.2, 0.2, 1.2, 1.45, -0.03, 0.03, "holo_azul")
    g.pop()
    cofre_tec(g, -3.75, zw - 0.9, 0)
    for (x, z) in ((3.8, zw - 0.6), (3.9, zw - 1.3)):
        caja_tec(g, x, z, 0.0, 0.9, 0.7, 0, "naranja", "franja")
    ventisquero(g, L / 2 + 0.3, 0.5, 4.0, 1.2, 0.7, math.pi / 2, 813)
    return g.objeto("pn_tienda", (L, W), Hw + c["sube"] + 1.8, bisel=0.1)


# --- por dentro (calidas: madera, cobre y luz naranja, como la lamina de la ventana helada)

def paneles_pared(g, X0, X1, Z0, Z1, H, k_bajo="madera_osc", k_alto="madera"):
    """Friso de madera oscura hasta 1 m, listones claros por encima y una tuberia de cobre corrida
    bajo el techo, en las cuatro paredes (marcos que miran a la sala)."""
    for (lado, ox, oz, mw) in ((0, 0.0, Z1, (X1 - X0) / 2), (2, 0.0, Z0, (X1 - X0) / 2), (1, X0, (Z0 + Z1) / 2, (Z1 - Z0) / 2),
                               (3, X1, (Z0 + Z1) / 2, (Z1 - Z0) / 2)):
        g.push(ox if lado % 2 else (X0 + X1) / 2, 0, oz, lado)
        g.caja(-mw, mw, 0.0, 1.0, -0.03, 0.0, k_bajo)
        g.caja(-mw, mw, 1.0, 1.06, -0.06, 0.0, "cobre")
        g.caja(-mw, mw, 1.06, H, -0.015, 0.0, "cobre" if k_bajo == "casco_gris" else "madera_clara")
        n = int(mw * 2 / 0.9)
        for j in range(n + 1):
            x = -mw + j * (2 * mw / max(n, 1))
            g.caja(x - 0.03, x + 0.03, 1.06, H, -0.04, 0.0, k_alto)
        g.tubo((-mw, H - 0.18, -0.12), (mw, H - 0.18, -0.12), 0.06, "cobre", lados=6)
        g.pop()


def suelo_tablas(g, X0, X1, Z0, Z1, y=0.075):
    g.caja(X0, X1, 0.0, y - 0.01, Z0, Z1, "madera_osc")
    n = int((X1 - X0) / 0.3)
    for j in range(n):
        x = X0 + j * (X1 - X0) / n
        g.caja(x + 0.01, x + (X1 - X0) / n - 0.01, y - 0.01, y, Z0, Z1, "madera" if j % 3 else "madera_clara")
    g.solido(X0, X1, -0.3, y, Z0, Z1)


def estufa(g, x, z, H):
    """Estufa de hierro con la boca encendida y el tubo hasta el techo (da calor de lamina)."""
    g.caja(x - 0.45, x + 0.45, 0.075, 0.15, z - 0.4, z + 0.4, "hormigon_frio")
    g.cil(x, 0.15, z, 0.32, 0.32, 0.85, "chasis", lados=10, solido=True)
    g.cil(x, 1.0, z, 0.36, 0.3, 0.08, "franja", lados=10)
    g.caja(x - 0.16, x + 0.16, 0.35, 0.6, z - 0.33, z - 0.3, "luz_ambar")
    g.cil(x, 1.08, z, 0.09, 0.09, H - 1.08, "chasis", lados=8)
    g.ancla("luz", x, 0.6, z - 0.6, 1.0, 0.5, 0.2, 4.5)


def cantina_dentro():
    """La sala de la cantina: tablas en el suelo, friso de madera y cobre, vigas de chapa, lamparas, la
    barra con su botellero, cuatro tragaperras junto a la puerta, la pantalla de las carreras en el
    fondo, mesas, banco corrido y una estufa encendida."""
    g = G(805)
    a = g.azar
    c = CANT
    e = c["e"]
    X0, X1, Z0, Z1, Y1 = -c["L"] / 2 + e, c["L"] / 2 - e, -c["W"] / 2 + e, c["W"] / 2 - e, c["Hw"] - 0.25
    suelo_tablas(g, X0, X1, Z0, Z1)
    g.ancla("sala", X0, 0.0, Z0)
    g.ancla("sala", X1, Y1, Z1)
    paneles_pared(g, X0, X1, Z0, Z1, Y1)
    for j in range(7):
        x = X0 + 0.8 + j * (X1 - X0 - 1.6) / 6
        g.caja(x - 0.08, x + 0.08, Y1 - 0.22, Y1, Z0, Z1, "chasis")
    # ventanas por dentro (cristal encendido) y marco de la puerta
    for x in (-4.6, 4.6):
        g.caja(x - 0.85, x + 0.85, 1.0, 2.5, Z0, Z0 + 0.05, "franja")
        g.caja(x - 0.75, x + 0.75, 1.1, 2.4, Z0 + 0.05, Z0 + 0.06, "ventana")
    # tragaperras
    for x in (-3.4, -2.5, 2.5, 3.4):
        g.ancla("traga", x, 0.1, Z0 + 0.42)
        g.caja(x - 0.46, x + 0.46, 0.075, 0.1, Z0, Z0 + 0.82, "rejilla")
    # la barra (lado +X)
    bx0, bx1, bz0, bz1 = X1 - 3.3, X1 - 2.65, -2.4, 2.6
    g.caja(bx0 + 0.05, bx1, 0.075, 1.02, bz0, bz1, "madera_osc")
    for j in range(int((bz1 - bz0) / 0.5)):
        z = bz0 + 0.25 + j * 0.5
        g.caja(bx0 + 0.02, bx0 + 0.06, 0.15, 0.95, z - 0.18, z + 0.18, "cobre")
    g.caja(bx0 - 0.12, bx1 + 0.08, 1.02, 1.1, bz0 - 0.1, bz1 + 0.1, "madera_clara")
    g.caja(bx0 - 0.02, bx0 + 0.02, 0.18, 0.22, bz0, bz1, "cobre")
    g.caja(bx1, X1, 0.075, 1.02, bz1, bz1 + 0.6, "madera_osc")
    g.caja(bx1, X1, 1.02, 1.1, bz1 - 0.05, bz1 + 0.65, "madera_clara")
    g.caja(bx0 + 0.05, bx0 + 0.6, 0.3, 0.36, bz0, bz1, "luz_ambar")
    g.solido(bx0 - 0.12, bx1 + 0.08, 0.0, 1.1, bz0 - 0.1, bz1 + 0.1)
    g.solido(bx1, X1, 0.0, 1.1, bz1, bz1 + 0.65)
    for z in (-1.8, -0.7, 0.4, 1.5):
        taburete(g, bx0 - 0.5, z)
    g.ancla("barra", bx0 - 0.6, 0.075, bz0 + 0.2)
    g.ancla("barra", bx0 - 0.6, 0.075, bz1 - 0.2)
    for z in (-1.4, 0.2, 1.9):
        g.cil(bx0 + 0.25, 1.1, z, 0.045, 0.05, 0.13, "fruta_a", lados=6)
    for z in (-0.5, 1.0):
        g.cil(bx0 + 0.35, 1.1, z, 0.06, 0.06, 0.06, "metal", lados=8)
        g.cil(bx0 + 0.35, 1.16, z, 0.025, 0.025, 0.35, "cobre", lados=6)
        g.tubo((bx0 + 0.35, 1.48, z), (bx0 + 0.15, 1.48, z), 0.025, "cobre", lados=6)
    g.caja(bx0 + 0.15, bx0 + 0.55, 1.1, 1.38, 2.0, 2.45, "gris_tec")
    g.caja(bx0 + 0.13, bx0 + 0.15, 1.2, 1.33, 2.05, 2.4, "pantalla")
    # botellero contra la pared
    g.push(X1, 0, 0.1, 3)
    g.caja(-2.6, 2.6, 0.075, 1.0, -0.55, 0.0, "madera_osc")
    g.caja(-2.65, 2.65, 1.0, 1.06, -0.6, 0.0, "madera_clara")
    for yb in (1.45, 1.9, 2.35):
        g.caja(-2.3, 2.3, yb - 0.04, yb, -0.3, 0.0, "madera")
        botellas(g, -2.2, 2.2, yb, -0.15)
    g.caja(-1.0, 0.6, 2.62, 2.95, -0.03, 0.0, "franja")
    g.caja(-0.95, 0.55, 2.65, 2.92, -0.04, -0.03, "luz_ambar")
    g.pop()
    g.solido(X1 - 0.6, X1, 0.0, 2.9, 0.1 - 2.6, 0.1 + 2.6)
    g.ancla("camarero", X1 - 1.3, 0.075, 0.2, 3)
    g.ancla("parroquiano", bx0 - 0.6, 0.075, -1.2, 1)
    g.ancla("parroquiano", -4.6, 0.075, 0.9, 2)
    # el fondo: pantalla de las carreras y banco corrido
    tx, ty, tw, th = -1.4, 2.0, 3.2, 1.8
    g.push(0.0, 0, Z1, 0)
    g.caja(tx - tw / 2 - 0.12, tx + tw / 2 + 0.12, ty - th / 2 - 0.12, ty + th / 2 + 0.12, -0.12, 0.0, "franja")
    g.caja(tx - tw / 2, tx + tw / 2, ty - th / 2, ty + th / 2, -0.13, -0.12, "pantalla")
    g.pop()
    g.ancla("tele", tx, ty, Z1 - 0.135, tw, th)
    g.caja(-5.8, -0.6, 0.075, 0.45, Z1 - 0.55, Z1, "madera_osc")
    g.caja(-5.8, -0.6, 0.45, 0.52, Z1 - 0.6, Z1, "naranja")
    g.solido(-5.8, -0.6, 0.0, 0.52, Z1 - 0.6, Z1)
    # estufa en la pared de la izquierda, con leña al lado
    estufa(g, X0 + 0.7, 0.4, Y1)
    for k in range(4):
        g.tubo((X0 + 0.25, 0.1 + k * 0.12, 1.25), (X0 + 0.25, 0.1 + k * 0.12, 1.85), 0.06, "madera", lados=5)
    # mesas y lamparas
    for (x, z) in ((-4.2, -1.6), (-1.6, -0.2), (0.6, 1.5), (0.8, -2.2)):
        mesa_redonda(g, x, z)
    for (x, z) in ((-4.0, -1.2), (-1.5, 0.0), (0.8, 1.6), (2.8, 0.2), (0.6, -2.4)):
        farol_colgado(g, x, z, Y1 - 0.22, 2.35, "luz_ambar")
    # cuatro luces bastan (la estufa y tres faroles): cada OmniLight de mas cuesta dentro
    g.anclas["luz"] = g.anclas.get("luz", [])[:4]
    return objeto_dentro(g, "pn_cantina_dentro", (X1 - X0, Z1 - Z0), Y1)


def tienda_dentro():
    """La tienda del chatarrero por dentro: el mostrador, estanterias de chapa con genero, banco de
    trabajo, barriles y chatarra, piezas colgadas y una estufa."""
    g = G(815)
    a = g.azar
    c = TIEN
    e = c["e"]
    X0, X1, Z0, Z1, Y1 = -c["L"] / 2 + e, c["L"] / 2 - e, -c["W"] / 2 + e, c["W"] / 2 - e, c["Hw"] - 0.25
    g.caja(X0, X1, 0.0, 0.07, Z0, Z1, "rejilla")
    g.solido(X0, X1, -0.3, 0.07, Z0, Z1)
    g.ancla("sala", X0, 0.0, Z0)
    g.ancla("sala", X1, Y1, Z1)
    paneles_pared(g, X0, X1, Z0, Z1, Y1, "casco_gris", "madera")
    g.caja(-2.6, -1.5, 1.05, 1.32, Z0 + 0.15, Z0 + 0.55, "gris_tec")
    g.caja(-2.55, -1.55, 1.18, 1.3, Z0 + 0.55, Z0 + 0.57, "pantalla")
    g.ancla("mostrador", -0.8, 0.07, Z0 + 1.2)

    def estanteria(x0, x1, zf, prof=0.5):
        for x in (x0, x1):
            g.caja(x - 0.04, x + 0.04, 0.07, 2.6, zf - prof, zf, "chasis")
        for yb in (0.35, 1.05, 1.75, 2.45):
            g.caja(x0, x1, yb - 0.04, yb, zf - prof, zf, "rejilla")
            x = x0 + 0.1
            while x < x1 - 0.3:
                q = a.random()
                if q < 0.3:
                    g.cil(x + 0.15, yb, zf - prof / 2, 0.14, 0.14, a.uniform(0.25, 0.55), a.choice(("metal", "cobre", "naranja")), lados=10)
                    x += 0.35
                elif q < 0.6:
                    w = a.uniform(0.3, 0.55)
                    g.caja(x, x + w, yb, yb + a.uniform(0.2, 0.45), zf - prof + 0.05, zf - 0.05, a.choice(("verde_mil", "gris_tec", "naranja", "casco")))
                    x += w + 0.06
                elif q < 0.85:
                    g.cil(x + 0.2, yb, zf - prof / 2, 0.2, 0.2, 0.12, "franja", lados=10)
                    x += 0.45
                else:
                    x += 0.3
        g.solido(x0 - 0.05, x1 + 0.05, 0.0, 2.6, zf - prof, zf)
    estanteria(X0 + 0.1, 1.4, Z1)
    # banco de trabajo
    g.push(X0, 0, 0.6, 1)
    g.caja(-1.3, 1.3, 0.85, 0.92, -0.75, 0.0, "madera")
    for x in (-1.2, 1.2):
        for z in (-0.68, -0.08):
            g.caja(x - 0.05, x + 0.05, 0.07, 0.85, z - 0.05, z + 0.05, "chasis")
    g.caja(-1.3, 1.3, 1.2, 2.3, -0.03, 0.0, "rejilla")
    for k in range(8):
        x = -1.1 + k * 0.3
        g.caja(x - 0.03, x + 0.03, 1.45, 2.0, -0.06, -0.03, a.choice(("metal", "naranja", "chasis")))
    g.cil(-0.6, 0.92, -0.4, 0.15, 0.12, 0.25, "naranja", lados=8)
    g.pop()
    g.solido(X0, X0 + 0.8, 0.0, 0.95, 0.6 - 1.3, 0.6 + 1.3)
    # junto a la puerta: bidones, cajas y chatarra
    for (x, z) in ((X1 - 0.4, Z1 - 0.4), (X1 - 1.1, Z1 - 0.45)):
        g.cil(x, 0.07, z, 0.3, 0.3, 0.85, a.choice(("naranja", "casco_azul", "verde_mil")), lados=10, solido=True)
    caja_tec(g, X1 - 0.6, 0.6, 0.07, 0.9, 0.7, 0, "casco", "naranja")
    for _ in range(8):
        x, z = a.uniform(1.0, 2.0), a.uniform(0.6, 1.6)
        g.caja(x - 0.22, x + 0.22, 0.07, 0.07 + a.uniform(0.1, 0.35), z - 0.18, z + 0.18, a.choice(("oxido", "metal", "gris_tec", "cobre")))
    g.solido(0.8, 2.2, 0.0, 0.45, 0.4, 1.8)
    estufa(g, X1 - 0.6, -0.9, Y1)
    for (x, z) in ((-1.6, -0.3), (0.6, 1.2)):
        farol_colgado(g, x, z, Y1 - 0.2, 2.25, "luz_ambar")
    g.ancla("luz", -0.8, 2.2, Z0 + 0.6, 0.6, 0.85, 1.0, 4.0)
    return objeto_dentro(g, "pn_tienda_dentro", (X1 - X0, Z1 - Z0), Y1)


# ============================================================ catalogo y exportacion

def _piezas():
    """(nombre, funcion) de todas las piezas del kit."""
    out = [
        ("pn_modulo_a", lambda: modulo("pn_modulo_a", 6.4, 501)),
        ("pn_modulo_b", lambda: modulo("pn_modulo_b", 8.8, 502, trastos=("respiradero", "antena", "baliza", "equipo"))),
        ("pn_modulo_c", lambda: modulo("pn_modulo_c", 11.2, 503, trastos=("respiradero", "escotilla", "equipo", "baliza"))),
        ("pn_modulo_a_g", lambda: modulo("pn_modulo_a_g", 6.4, 511, casco="casco_gris")),
        ("pn_modulo_b_g", lambda: modulo("pn_modulo_b_g", 8.8, 512, casco="casco_gris", trastos=("respiradero", "escotilla", "antena"))),
        ("pn_pista", pista), ("pn_pasarela", pasarela), ("pn_ranura", ranura), ("pn_bahia", bahia),
        ("pn_terminal", terminal), ("pn_almacen", almacen),
        ("pn_cupula_naranja", lambda: cupula_geo("pn_cupula_naranja", "cristal_naranja", 661, "huerto")),
        ("pn_cupula_amarilla", lambda: cupula_geo("pn_cupula_amarilla", "cristal_amarillo", 662, "huerto")),
        ("pn_cupula_azul", lambda: cupula_geo("pn_cupula_azul", "cristal_azul", 663, "lab")),
        ("pn_tunel", tunel),
        ("pn_cupula_oct", lambda: cupula_oct("pn_cupula_oct", 671)),
        ("pn_cupula_oct_g", lambda: cupula_oct("pn_cupula_oct_g", 672, casco="casco_gris")),
        ("pn_pino_a", lambda: pino("pn_pino_a", 681, 7.5, 4)), ("pn_pino_b", lambda: pino("pn_pino_b", 682, 10.0, 5, 0.9)),
        ("pn_pino_c", lambda: pino("pn_pino_c", 683, 5.0, 3, 1.1)), ("pn_pino_d", lambda: pino("pn_pino_d", 684, 12.5, 6, 0.8)),
        ("pn_arbol_nieve", lambda: pino_redondo("pn_arbol_nieve", 685, 4.2)),
        ("pn_roca_a", lambda: roca_hielo("pn_roca_a", 691, 6.0, 4.5, 4.5)), ("pn_roca_b", lambda: roca_hielo("pn_roca_b", 692, 9.0, 8.0, 6.5)),
        ("pn_roca_c", lambda: roca_hielo("pn_roca_c", 693, 4.0, 3.0, 3.5)), ("pn_roca_d", lambda: roca_hielo("pn_roca_d", 694, 13.0, 11.0, 9.0)),
        ("pn_cristales_a", lambda: cristales("pn_cristales_a", 701, 6, 2.2)), ("pn_cristales_b", lambda: cristales("pn_cristales_b", 702, 9, 3.4)),
        ("pn_farola_baja", farola_baja), ("pn_farola", farola), ("pn_parabolica", parabolica_grande), ("pn_torre_radio", torre_radio),
        ("pn_cajas_a", lambda: p_cajas("pn_cajas_a", 751, 2)), ("pn_cajas_b", lambda: p_cajas("pn_cajas_b", 752, 4)),
        ("pn_cajas_c", lambda: p_cajas("pn_cajas_c", 753, 6)),
        ("pn_bidones", p_bidones), ("pn_deposito", p_deposito), ("pn_generador", p_generador), ("pn_contenedor", p_contenedor),
        ("pn_tanques", p_tanques), ("pn_paneles", p_paneles), ("pn_mastil", p_mastil), ("pn_grua", p_grua),
        ("pn_oruga", lambda: p_vehiculo("pn_oruga", "oruga", 761)), ("pn_rover", lambda: p_vehiculo("pn_rover", "rover", 762)),
        ("pn_motos", lambda: p_vehiculo("pn_motos", "motos", 763)),
        ("pn_trineo_cajas", lambda: trineo_carga("pn_trineo_cajas", True)), ("pn_trineo_vacio", lambda: trineo_carga("pn_trineo_vacio", False)),
        ("pn_cantina", cantina), ("pn_tienda", tienda), ("pn_cantina_dentro", cantina_dentro), ("pn_tienda_dentro", tienda_dentro),
    ]
    for d in range(10):
        out.append(("pn_dig_%d" % d, (lambda d=d: pieza_digito(d))))
    return out


def construye_todo(solo=None):
    # lo que quede de una pasada anterior (si no, los nombres salen con .001)
    for o in list(bpy.data.objects):
        if o.name.startswith("pn_"):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("pn_") and me.users == 0:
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
    """Regenera solo esas piezas y las mezcla en el kit.json que ya hay."""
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
        print("[NIEVE] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
