# EL PECIO DEL SALVAMENTO: un carguero costero de 34 m, partido y oxidado.
#
#     E:/BLENDER/blender.exe -b --python tools/blender_pecio.py
#     (y luego godot --headless --path client --import)
#
# Sale en client/assets/salvamento/pecio.glb. Lo coloca Salvamento.gd igual
# que a las cajas de antes: el origen 1,8 m por debajo del mar, escorado 24
# grados. Por eso el casco va de la quilla (-4,5) a la borda (+2,5 en el
# centro, +4 en la proa), como la caja de 7 m que sustituye.
#
# Ejes de Blender: X babor-estribor, Y eslora (proa hacia +Y), Z arriba.
# En el glb, +Y de Blender sale como -Z de Godot: la proa mira a -Z.

import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix

SALIDA = r"E:\naves mmo\client\assets\salvamento"
os.makedirs(SALIDA, exist_ok=True)
random.seed(7)

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(nombre, color, rug=0.8, metal=0.2, emision=None, fuerza=0.0):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    p.inputs["Roughness"].default_value = rug
    p.inputs["Metallic"].default_value = metal
    if emision is not None:
        p.inputs["Emission Color"].default_value = (emision[0], emision[1], emision[2], 1.0)
        p.inputs["Emission Strength"].default_value = fuerza
    return m


MATS = [
    material("Pecio_Obra_Viva", (0.42, 0.10, 0.06), 0.85, 0.1),     # 0 rojo de antiincrustante
    material("Pecio_Casco", (0.07, 0.09, 0.11), 0.7, 0.35),         # 1 casco gris azulado oscuro
    material("Pecio_Oxido", (0.26, 0.11, 0.05), 0.95, 0.1),         # 2 chorretones de oxido
    material("Pecio_Cubierta", (0.24, 0.16, 0.10), 0.9, 0.15),      # 3 cubierta
    material("Pecio_Puente", (0.66, 0.63, 0.55), 0.75, 0.05),       # 4 blanco sucio
    material("Pecio_Oscuro", (0.015, 0.015, 0.02), 1.0, 0.0),       # 5 interiores y brechas
    material("Pecio_Cristal", (0.03, 0.05, 0.06), 0.15, 0.6),       # 6 ventanas
    material("Pecio_Chimenea", (0.55, 0.32, 0.05), 0.8, 0.1),       # 7 franja de la naviera
    material("Pecio_Verdin", (0.12, 0.20, 0.12), 1.0, 0.0),         # 8 algas en la linea de flotacion
]
OBRA_VIVA, CASCO, OXIDO, CUBIERTA, PUENTE, OSCURO, CRISTAL, CHIMENEA, VERDIN = range(9)


class Malla:
    def __init__(self):
        self.bm = bmesh.new()

    def cara(self, pts, mat):
        vs = [self.bm.verts.new(p) for p in pts]
        f = self.bm.faces.new(vs)
        f.material_index = mat
        return f

    def caja(self, c, s, mat, rot=None, mats_caras=None):
        """Caja de centro c y tamano s; rot es una Matrix 3x3 opcional."""
        hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
        esq = [Vector((x, y, z)) for x in (-hx, hx) for y in (-hy, hy) for z in (-hz, hz)]
        if rot is not None:
            esq = [rot @ e for e in esq]
        esq = [Vector(c) + e for e in esq]
        caras = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        for k, f in enumerate(caras):
            self.cara([esq[i] for i in f], mats_caras[k] if mats_caras else mat)

    def cilindro(self, a, b, r, mat, lados=10):
        a, b = Vector(a), Vector(b)
        eje = (b - a).normalized()
        u = eje.cross(Vector((0, 0, 1)) if abs(eje.z) < 0.9 else Vector((1, 0, 0))).normalized()
        v = eje.cross(u)
        anillo_a, anillo_b = [], []
        for i in range(lados):
            t = 2 * math.pi * i / lados
            d = (u * math.cos(t) + v * math.sin(t)) * r
            anillo_a.append(a + d)
            anillo_b.append(b + d)
        for i in range(lados):
            j = (i + 1) % lados
            self.cara([anillo_a[i], anillo_a[j], anillo_b[j], anillo_b[i]], mat)
        self.cara(list(reversed(anillo_a)), mat)
        self.cara(anillo_b, mat)

    def objeto(self, nombre, transforma=None):
        if transforma is not None:
            bmesh.ops.transform(self.bm, matrix=transforma, verts=self.bm.verts)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(nombre)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in MATS:
            me.materials.append(m)
        for p in me.polygons:
            p.use_smooth = False
        ob = bpy.data.objects.new(nombre, me)
        bpy.context.collection.objects.link(ob)
        return ob


# --- El casco: secciones a lo largo de la eslora ---------------------------
ESLORA = 34.0
MANGA = 8.6
QUILLA = -4.5
FLOTACION = -1.2     # donde cambia el rojo por el gris (ya no coincide con el mar: esta escorado)


def semimanga(y):
    t = (y + ESLORA / 2) / ESLORA          # 0 popa, 1 proa
    if t > 0.72:                           # la proa se afila
        k = (t - 0.72) / 0.28
        return MANGA / 2 * (1.0 - k ** 1.6 * 0.96)
    if t < 0.08:                           # popa algo redondeada
        return MANGA / 2 * (0.82 + 0.18 * t / 0.08)
    return MANGA / 2


def borda(y):
    t = (y + ESLORA / 2) / ESLORA
    return 2.5 + 1.6 * max(0.0, t - 0.75) / 0.25 + 0.4 * max(0.0, 0.12 - t) / 0.12


def fondo(y):
    t = (y + ESLORA / 2) / ESLORA
    if t > 0.85:                           # la roda sube hacia la proa
        return QUILLA + 2.8 * ((t - 0.85) / 0.15) ** 1.4
    return QUILLA


def seccion(y, ruido=0.0):
    """Perfil de babor a estribor: borda, codillo, pantoque, quilla."""
    w, z0, z1 = semimanga(y), fondo(y), borda(y)
    perfil = [
        (w, z1),
        (w, FLOTACION + 0.6),
        (w * 0.97, FLOTACION - 0.6),
        (w * 0.86, z0 + 1.1),
        (w * 0.55, z0 + 0.15),
        (0.0, z0),
    ]
    puntos = []
    for x, z in perfil:
        dx = random.uniform(-ruido, ruido)
        dz = random.uniform(-ruido, ruido)
        puntos.append(Vector((x + dx, y, z + dz)))
    for x, z in reversed(perfil[:-1]):
        dx = random.uniform(-ruido, ruido)
        dz = random.uniform(-ruido, ruido)
        puntos.append(Vector((-x - dx, y, z + dz)))
    return puntos


def mat_franja(i, z_media, oxidadas):
    if z_media < FLOTACION - 0.3:
        return OBRA_VIVA
    if z_media < FLOTACION + 0.3:
        return VERDIN
    if i in oxidadas:
        return OXIDO
    return CASCO


def tramo_casco(m, y0, y1, pasos, rotura_ini=False, rotura_fin=False):
    """Un trozo de casco con su cubierta. Los extremos rotos quedan abiertos,
    mellados y con una tapa oscura un poco metida (el hueco de la bodega)."""
    ys = [y0 + (y1 - y0) * k / pasos for k in range(pasos + 1)]
    secciones = []
    for k, y in enumerate(ys):
        roto = (k == 0 and rotura_ini) or (k == pasos and rotura_fin)
        secciones.append(seccion(y, 0.55 if roto else 0.0))
    n = len(secciones[0])
    for k in range(pasos):
        a, b = secciones[k], secciones[k + 1]
        for i in range(n - 1):
            z_media = (a[i].z + a[i + 1].z) / 2
            # chorretones verticales: misma franja de eslora, solo en la obra muerta
            lado = "b" if a[i].x > 0 else "e"
            oxido = random.random() < 0.11 and (k + (lado == "b")) % 3 != 0
            mat = mat_franja(i, z_media, {i} if oxido else set())
            m.cara([a[i], a[i + 1], b[i + 1], b[i]], mat)
        # cubierta: de borda a borda
        m.cara([a[0], b[0], b[-1], a[-1]], CUBIERTA)
    # tapas: la popa y la proa cerradas; la rotura, hueco oscuro metido 1,5 m
    for k, roto in ((0, rotura_ini), (pasos, rotura_fin)):
        s = secciones[k]
        if roto:
            hacia = 1.5 if k == 0 else -1.5
            m.cara([p + Vector((0, hacia, 0)) for p in s], OSCURO)
            # brecha: chapa doblada hacia fuera en la rotura
            for j in range(0, n - 1, 2):
                p = s[j]
                fuera = Vector((math.copysign(0.6, p.x) if abs(p.x) > 0.1 else 0, -hacia * 0.4, 0.3))
                m.cara([p, s[j + 1], s[j + 1] + fuera, p + fuera * 1.4], OXIDO)
        else:
            m.cara(s if k == 0 else list(reversed(s)), CASCO)


# Proa: de la rotura (y=-1) a la roda.
proa = Malla()
tramo_casco(proa, -1.0, ESLORA / 2, 18, rotura_ini=True)
# castillo de proa
proa.caja((0, 13.6, borda(13.6) + 0.6), (5.4, 5.2, 1.2), CUBIERTA, mats_caras=[PUENTE, PUENTE, PUENTE, PUENTE, PUENTE, CUBIERTA])
# escotillas de bodega (una arrancada y torcida)
proa.caja((0, 7.5, 2.9), (5.6, 6.0, 0.8), CASCO, mats_caras=[OXIDO, OXIDO, CASCO, CASCO, CASCO, OXIDO])
proa.caja((0.6, 1.8, 2.75), (5.6, 4.2, 0.5), OSCURO)          # la bodega abierta
proa.caja((3.6, 1.2, 3.4), (4.6, 3.6, 0.25), OXIDO, rot=Matrix.Rotation(math.radians(-38), 3, "Y"))  # tapa caida
# grua de cubierta, con la pluma partida colgando
proa.cilindro((0, 4.6, 2.5), (0, 4.6, 8.0), 0.45, PUENTE)
proa.caja((0, 4.6, 8.2), (1.4, 1.4, 1.0), CHIMENEA)
proa.cilindro((0.3, 5.0, 8.2), (2.4, 11.2, 9.6), 0.22, CHIMENEA)
proa.cilindro((2.4, 11.2, 9.6), (3.4, 12.4, 4.2), 0.18, OXIDO)
# palo de proa
proa.cilindro((0, 15.0, borda(15.0) + 1.2), (0, 15.4, 12.0), 0.22, OXIDO)
proa.cilindro((-1.6, 15.2, 9.5), (1.6, 15.2, 9.5), 0.12, OXIDO)
# ancla en el escoben
proa.caja((semimanga(15.0) + 0.15, 15.0, 1.6), (0.3, 1.2, 1.8), OSCURO)
# brechas en el costado
for (x, y, z, sy, sz) in ((1, 9.0, -0.2, 2.6, 1.6), (-1, 4.0, 0.4, 1.8, 1.2), (1, 0.6, -1.6, 2.2, 2.0)):
    proa.caja((x * (semimanga(y) + 0.06), y, z), (0.2, sy, sz), OSCURO)

# Popa: de la popa (y=-17) a la rotura (y=-3), hundida y girada.
popa = Malla()
tramo_casco(popa, -ESLORA / 2, -3.0, 12, rotura_fin=True)
# superestructura de tres alturas
for nivel, (ancho, largo, alto) in enumerate(((7.6, 7.0, 2.6), (6.6, 6.0, 2.4), (5.6, 4.6, 2.3))):
    zc = borda(-11.0) + sum((2.6, 2.4, 2.3)[:nivel]) + alto / 2
    popa.caja((0, -11.5 - nivel * 0.3, zc), (ancho, largo, alto), PUENTE)
    # ventanas en la cara de proa y en los costados
    zv = zc + 0.35
    for i in range(5 if nivel < 2 else 6):
        x = -ancho / 2 + 0.8 + i * (ancho - 1.6) / (4 if nivel < 2 else 5)
        rota = random.random() < 0.35
        popa.caja((x, -11.5 - nivel * 0.3 + largo / 2 + 0.03, zv), (0.8, 0.1, 0.8 if nivel < 2 else 1.1),
                  OSCURO if rota else CRISTAL)
    for lado in (-1, 1):
        for i in range(3):
            y = -11.5 - nivel * 0.3 - largo / 2 + 1.2 + i * (largo - 2.4) / 2
            popa.caja((lado * (ancho / 2 + 0.03), y, zv), (0.1, 0.7, 0.7), CRISTAL)
# alerones del puente
zp = borda(-11.0) + 2.6 + 2.4 + 2.3 / 2
popa.caja((0, -10.8, zp + 0.2), (10.4, 1.4, 0.25), PUENTE)
# chimenea, con su franja
zc0 = borda(-15.0)
popa.caja((0, -15.2, zc0 + 3.2), (2.2, 2.6, 4.8), CASCO)
popa.caja((0, -15.2, zc0 + 4.6), (2.26, 2.66, 0.9), CHIMENEA)
popa.caja((0, -15.2, zc0 + 5.65), (2.0, 2.4, 0.15), OSCURO)
# radar y antenas sobre el puente
zt = borda(-11.0) + 2.6 + 2.4 + 2.3
popa.cilindro((0, -12.2, zt), (0, -12.2, zt + 3.4), 0.12, OXIDO)
popa.caja((0, -12.2, zt + 3.5), (2.6, 0.25, 0.18), OSCURO, rot=Matrix.Rotation(math.radians(30), 3, "Z"))
popa.cilindro((1.6, -12.8, zt), (1.9, -12.8, zt + 2.2), 0.06, OXIDO)
# pescante de bote vacio
for lado in (-1, 1):
    popa.cilindro((lado * 3.7, -9.0, borda(-9.0) + 2.6), (lado * 4.8, -9.0, borda(-9.0) + 4.2), 0.12, OXIDO)
# timon asomando
popa.caja((0, -ESLORA / 2 - 0.4, QUILLA + 1.4), (0.4, 1.6, 2.6), OBRA_VIVA)
# brecha grande junto a la rotura
popa.caja((-(semimanga(-5) + 0.06), -5.0, 0.0), (0.2, 3.0, 2.4), OSCURO)

ob_proa = proa.objeto("Pecio_Proa")
# la popa se hunde de culo y se tuerce un poco respecto a la proa
giro = (Matrix.Translation((0.3, -1.6, -1.4))
        @ Matrix.Rotation(math.radians(-7.0), 4, "X")
        @ Matrix.Rotation(math.radians(5.0), 4, "Y")
        @ Matrix.Rotation(math.radians(-4.0), 4, "Z"))
ob_popa = popa.objeto("Pecio_Popa", giro)

objs = [ob_proa, ob_popa]
with bpy.context.temp_override(active_object=ob_proa, object=ob_proa,
                               selected_objects=objs, selected_editable_objects=objs):
    bpy.ops.object.join()
ob_proa.name = "Pecio"
bpy.ops.object.select_all(action='SELECT')
ruta = os.path.join(SALIDA, "pecio.glb")
bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True, export_apply=True)
print("PECIO", ruta, len(ob_proa.data.polygons), "caras")
