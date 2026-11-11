# Base para los edificios de las ciudades (tools/blender_ciudad.py).
#
# A diferencia de las casas, estos modelos NO llevan materiales: llevan COLOR DE VERTICE,
# el mismo que usa el shader de la ciudad (client/shaders/planet_city.gdshader):
#   RGB = color de la fachada; ALFA = luz propia
#     0        estructura muerta (sin ventanas)
#     0.05-.85 fachada con ventanas que se encienden de noche
#     0.93     neon (emite su propio color)
#     1.0      baliza (siempre encendida)
# El juego pinta estos modelos con ESE shader, asi que las ventanas, el dia y la noche y el
# neon funcionan igual que en el resto de la ciudad: aqui solo se modela la SILUETA.
#
# Origen: centro de la planta, a nivel de calle (z = 0). Bajo el suelo va un zocalo enterrado.
# Blender es z-arriba; el exportador lo pasa a y-arriba.

import bpy
import json
import math
import os
from mathutils import Vector

SALIDA = r"E:\naves mmo\client\assets\ciudad"
os.makedirs(SALIDA, exist_ok=True)

ZOCALO = 30.0
EST = (0.16, 0.155, 0.145, 0.0)         # estructura muerta


def neon(c):
    return (c[0], c[1], c[2], 0.93)


def baliza(c=(0.95, 0.30, 0.22)):
    return (c[0], c[1], c[2], 1.0)


class Edif:
    def __init__(self, nombre, w=40.0, d=40.0):
        self.nombre = nombre
        self.w, self.d = w, d
        self.v, self.f, self.c = [], [], []
        self.lod = []          # cajas de la silueta lejana: (cx, cy, z0, sx, sy, sz, color)
        self.alto = 0.0

    # ---- primitivas ----
    def poly(self, pts, col, centro):
        pts = [Vector(p) for p in pts]
        n = Vector((0, 0, 0))
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            n.x += (a.y - b.y) * (a.z + b.z)
            n.y += (a.z - b.z) * (a.x + b.x)
            n.z += (a.x - b.x) * (a.y + b.y)
        c = sum(pts, Vector()) / len(pts)
        if n.dot(c - Vector(centro)) < 0:
            pts.reverse()
        b0 = len(self.v)
        for p in pts:
            self.v.append((p.x, p.y, p.z))
            self.c.append(col)
        self.f.append(tuple(range(b0, b0 + len(pts))))

    def hexa(self, q, col):
        """8 esquinas: 4 de abajo y 4 de arriba, en orden ciclico."""
        cen = sum((Vector(p) for p in q), Vector()) / 8
        for idx in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            self.poly([q[i] for i in idx], col, cen)
        self.alto = max(self.alto, max(p[2] for p in q))

    def caja(self, cx, cy, z0, sx, sy, sz, col, lod=False):
        x0, x1, y0, y1, z1 = cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2, z0 + sz
        self.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                   (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], col)
        if lod:
            self.lod.append((cx, cy, z0, sx, sy, sz, col))

    def tronco(self, cx, cy, z0, sx, sy, sx2, sy2, h, col, lod=False):
        """Tronco de piramide: base sx x sy, arriba sx2 x sy2."""
        a, b, c_, d = sx / 2, sy / 2, sx2 / 2, sy2 / 2
        self.hexa([(cx - a, cy - b, z0), (cx + a, cy - b, z0), (cx + a, cy + b, z0), (cx - a, cy + b, z0),
                   (cx - c_, cy - d, z0 + h), (cx + c_, cy - d, z0 + h), (cx + c_, cy + d, z0 + h), (cx - c_, cy + d, z0 + h)], col)
        if lod:
            m = (sx + sx2) / 2, (sy + sy2) / 2
            self.lod.append((cx, cy, z0, m[0], m[1], h, col))

    def cil(self, cx, cy, z0, r0, r1, h, col, lados=12, lod=False, fondo=False):
        cen = (cx, cy, z0 + h / 2)
        a = [(cx + math.cos(2 * math.pi * k / lados) * r0, cy + math.sin(2 * math.pi * k / lados) * r0, z0) for k in range(lados)]
        b = [(cx + math.cos(2 * math.pi * k / lados) * r1, cy + math.sin(2 * math.pi * k / lados) * r1, z0 + h) for k in range(lados)]
        for k in range(lados):
            k2 = (k + 1) % lados
            self.poly([a[k], a[k2], b[k2], b[k]], col, cen)
        if r1 > 0.05:
            self.poly(b, col, cen)
        if fondo:
            self.poly(a, col, cen)
        self.alto = max(self.alto, z0 + h)
        if lod:
            r = (r0 + r1) / 1.6
            self.lod.append((cx, cy, z0, r * 2, r * 2, h, col))

    def cono(self, cx, cy, z0, r, h, col, lados=8):
        self.cil(cx, cy, z0, r, 0.0, h, col, lados)

    def cupula(self, cx, cy, z0, r, h, col, lados=12, anillos=4):
        cen = (cx, cy, z0)
        ring = []
        for i in range(anillos + 1):
            fi = (math.pi / 2) * i / anillos
            ring.append([(cx + math.sin(fi) * math.cos(2 * math.pi * k / lados) * r,
                          cy + math.sin(fi) * math.sin(2 * math.pi * k / lados) * r,
                          z0 + math.cos(fi) * h) for k in range(lados)])
        for i in range(anillos):
            for k in range(lados):
                k2 = (k + 1) % lados
                if i == 0:
                    self.poly([ring[0][0], ring[1][k2], ring[1][k]], col, cen)
                else:
                    self.poly([ring[i][k], ring[i][k2], ring[i + 1][k2], ring[i + 1][k]], col, cen)
        self.alto = max(self.alto, z0 + h)

    def viga(self, p0, p1, r, col, lados=6):
        a, b = Vector(p0), Vector(p1)
        d = b - a
        if d.length < 1e-6:
            return
        e = d.normalized()
        aux = Vector((0, 0, 1)) if abs(e.z) < 0.95 else Vector((1, 0, 0))
        u = e.cross(aux).normalized()
        w = e.cross(u).normalized()
        cen = (a + b) / 2
        A = [a + (u * math.cos(2 * math.pi * k / lados) + w * math.sin(2 * math.pi * k / lados)) * r for k in range(lados)]
        B = [b + (u * math.cos(2 * math.pi * k / lados) + w * math.sin(2 * math.pi * k / lados)) * r for k in range(lados)]
        for k in range(lados):
            k2 = (k + 1) % lados
            self.poly([A[k], A[k2], B[k2], B[k]], col, cen)
        self.poly(B, col, cen)
        self.poly(A, col, cen)
        self.alto = max(self.alto, a.z, b.z)

    def tubo(self, p0, p1, r0, r1, col, lados=5):
        """Cilindro afilado entre dos puntos (ramas, hojas de palmera, patas inclinadas)."""
        a, b = Vector(p0), Vector(p1)
        d = b - a
        if d.length < 1e-6:
            return
        e = d.normalized()
        aux = Vector((0, 0, 1)) if abs(e.z) < 0.95 else Vector((1, 0, 0))
        u = e.cross(aux).normalized()
        w = e.cross(u).normalized()
        cen = (a + b) / 2
        A = [a + (u * math.cos(2 * math.pi * k / lados) + w * math.sin(2 * math.pi * k / lados)) * r0 for k in range(lados)]
        B = [b + (u * math.cos(2 * math.pi * k / lados) + w * math.sin(2 * math.pi * k / lados)) * r1 for k in range(lados)]
        for k in range(lados):
            k2 = (k + 1) % lados
            self.poly([A[k], A[k2], B[k2], B[k]], col, cen)
        self.poly(B, col, cen)
        self.poly(A, col, cen)
        self.alto = max(self.alto, a.z, b.z)

    # ---- piezas compuestas ----
    def plinto(self, sx, sy):
        self.caja(0, 0, -ZOCALO, sx, sy, ZOCALO + 0.5, EST)

    def parapeto(self, cx, cy, sx, sy, z, col, h=1.2, t=0.8):
        self.caja(cx, cy - sy / 2 + t / 2, z, sx, t, h, col)
        self.caja(cx, cy + sy / 2 - t / 2, z, sx, t, h, col)
        self.caja(cx - sx / 2 + t / 2, cy, z, t, sy - 2 * t, h, col)
        self.caja(cx + sx / 2 - t / 2, cy, z, t, sy - 2 * t, h, col)

    def banda(self, cx, cy, z, sx, sy, col, h=1.2, vuelo=0.4):
        """Cinturon alrededor de una masa: cornisa, franja de neon."""
        self.caja(cx, cy, z, sx + vuelo * 2, sy + vuelo * 2, h, col)

    def losas(self, cx, cy, sx, sy, z0, z1, paso, col, sal=1.4, h=0.5):
        z = z0
        while z < z1:
            self.caja(cx, cy, z, sx + 2 * sal, sy + 2 * sal, h, col)
            z += paso

    def antena(self, x, y, z, h, col, r=0.5, con_baliza=True):
        self.cil(x, y, z, r, r * 0.35, h, col, lados=6)
        if con_baliza:
            self.caja(x, y, z + h, 1.6, 1.6, 1.6, baliza())

    def plato(self, x, y, z, r, col, alto=1.6):
        self.cil(x, y, z, r * 0.15, r * 0.15, alto, col, lados=6)
        self.cil(x, y, z + alto, r, r * 0.2, r * 0.45, col, lados=10)

    def tanque(self, x, y, z, r, h, col, lados=10):
        for a in (0.4, 2.5, 4.6):
            self.viga((x + math.cos(a) * r * 0.7, y + math.sin(a) * r * 0.7, z),
                      (x + math.cos(a) * r * 0.7, y + math.sin(a) * r * 0.7, z + 1.5), 0.25, EST)
        self.cil(x, y, z + 1.5, r, r, h, col, lados)
        self.cono(x, y, z + 1.5 + h, r, r * 0.4, col, lados)

    def contrafuerte(self, x0, y0, x1, y1, zb, zt, ancho, col):
        """Puntal inclinado desde (x0,y0) a nivel de suelo hasta (x1,y1) a altura zt."""
        d = Vector((x1 - x0, y1 - y0, 0))
        n = Vector((-d.y, d.x, 0)).normalized() * (ancho / 2)
        b = [Vector((x0, y0, zb)) - n, Vector((x0, y0, zb)) + n]
        t = [Vector((x1, y1, zt)) - n * 0.6, Vector((x1, y1, zt)) + n * 0.6]
        a0, a1 = b[0], b[1]
        k = Vector((x0 - x1, y0 - y1, 0)).normalized() * (ancho * 0.9)
        self.hexa([tuple(a0), tuple(a1), tuple(a1 + k), tuple(a0 + k),
                   tuple(t[0]), tuple(t[1]), tuple(t[1] + k * 0.3), tuple(t[0] + k * 0.3)], col)

    # ---- salida ----
    def construye(self):
        me = bpy.data.meshes.new(self.nombre)
        me.from_pydata(self.v, [], self.f)
        me.update()
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.c):
            attr.data[i].color = c
        me.color_attributes.active_color = attr
        ob = bpy.data.objects.new(self.nombre, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def exporta(ed, fam):
    ob = ed.construye()
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA, "%s_%s.glb" % (fam, ed.nombre))
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_materials='NONE', export_vertex_color='ACTIVE')
    tris = sum(len(f) - 2 for f in ed.f)
    return {
        "id": ed.nombre, "familia": fam, "w": ed.w, "d": ed.d, "h": round(ed.alto, 1), "tris": tris,
        "lod": [[round(v, 2) for v in l[:6]] + [round(x, 4) for x in l[6]] for l in ed.lod],
    }, ob


# ---------------------------------------------------------------- planta baja
# Puertas, vitrinas, toldos y rotulos a pie de calle en la masa mas baja de cada edificio (la primera
# caja de silueta que arranca en el suelo). Es lo que se ve a ras de calle: sin ello las fachadas
# empiezan en un muro liso.
PB_SIN = ("cilindro", "rotonda", "minarete", "silos")


def _cara(e, lado, cx, cy, sx, sy, u, off, z0, wt, th, h, col):
    """Caja pegada a una cara de la masa: lado 0=-Y, 1=+Y, 2=-X, 3=+X; u a lo largo de la cara."""
    if lado < 2:
        y = cy + (sy / 2 + off) * (-1 if lado == 0 else 1)
        e.caja(cx + u, y, z0, wt, th, h, col)
    else:
        x = cx + (sx / 2 + off) * (-1 if lado == 2 else 1)
        e.caja(x, cy + u, z0, th, wt, h, col)


def planta_baja(e, pal):
    if e.nombre in PB_SIN or not e.lod:
        return
    cx, cy, z0, sx, sy, sz, _c = e.lod[0]
    if z0 > 0.1 or sx < 16 or sy < 16:
        return
    toldos, letreros, vitrina = pal["toldos"], pal["letreros"], pal["vitrina"]
    for lado in range(4):
        largo = sx if lado < 2 else sy
        n = max(1, int(largo // 9))
        paso = largo / n
        for i in range(n):
            u = -largo / 2 + paso * (i + 0.5)
            _cara(e, lado, cx, cy, sx, sy, u, 0.25, 0.0, 2.4, 0.5, 3.3, (0.02, 0.02, 0.03, 0.0))
            _cara(e, lado, cx, cy, sx, sy, u, 0.45, 3.3, 2.6, 0.15, 0.22, neon(letreros[(i + lado) % len(letreros)]))
            _cara(e, lado, cx, cy, sx, sy, u - 2.6, 0.2, 0.6, 1.6, 0.2, 2.4, neon(vitrina))
            _cara(e, lado, cx, cy, sx, sy, u + 2.6, 0.2, 0.6, 1.6, 0.2, 2.4, neon(vitrina))
            _cara(e, lado, cx, cy, sx, sy, u, 0.9, 3.9, min(paso - 1.0, 7.0), 1.8, 0.22, toldos[(i + lado) % len(toldos)])
            if i % 2 == 0:
                _cara(e, lado, cx, cy, sx, sy, u, 0.25, 4.7, 3.6, 0.3, 1.0, neon(letreros[(i + 2 * lado + 1) % len(letreros)]))
